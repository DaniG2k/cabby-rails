# The runtime checks, in a process of their own (test/rails/compatibility_test.rb runs it):
# once required, they apply to every channel of the process.
require "test_helper"
require "cabby/rails/compatibility"

# A value only the first call reads, and one only the last call sets: the same without Cabby.
class OrderChannel < ApplicationCable::Channel
  def subscribed = transmit({ last_seen: @last_seen })

  def seen = @last_seen = 1

  def speak = transmit({ closed: @closed })

  def unsubscribed = @closed = true
end

# Action Cable's own channel tests, which keep one instance for several calls.
class TickerChannelChecksTest < ActionCable::Channel::TestCase
  tests TickerChannel

  test "periodically raises when the channel subscribes" do
    error = assert_raises(Cabby::CompatibilityError) { subscribe }

    assert_equal "TickerChannel: `periodically` timers do not run: a channel instance lasts one RPC call. " \
                 "Use a job instead.", error.message
  end
end

class StreamCallbackChannelChecksTest < ActionCable::Channel::TestCase
  tests StreamCallbackChannel

  test "a stream callback or a custom coder raises" do
    stub_connection current_user: User.find(1)

    %w[block callback stream_for custom_coder].each do |kind|
      error = assert_raises(Cabby::CompatibilityError, kind) { subscribe kind: kind }

      assert_match(/\AStreamCallbackChannel: A (stream callback|coder other)/, error.message)
    end
  end

  test "streams that work" do
    stub_connection current_user: User.find(1)
    subscribe kind: "json_coder"

    assert_has_stream "callback_json_coder"
  end
end

class InstanceVariableChannelChecksTest < ActionCable::Channel::TestCase
  tests InstanceVariableChannel

  test "an instance variable an earlier call set raises where it is read" do
    subscribe room: "lobby"

    assert_equal [{ "prepared" => true }], transmissions
    assert_has_stream "ivar_lobby"

    error = assert_raises(Cabby::CompatibilityError) { perform :recall }

    assert_equal "InstanceVariableChannel#recall reads @room, which an earlier call set: a channel instance " \
                 "lasts one RPC call. Use `state_attr_accessor`.", error.message
  end

  test "values set and read in one call work; values do not carry from one call to the next" do
    subscribe room: "lobby"
    2.times { perform :shout_room }
    2.times { perform :count }

    shouted = { "room" => "LOBBY", "again" => "LOBBY" }

    assert_equal [shouted, shouted, { "count" => 1 }, { "count" => 1 }], transmissions.drop(1)
  end
end

class OrderChannelChecksTest < ActionCable::Channel::TestCase
  tests OrderChannel

  test "what an action sets, a later subscribe reads as nil, as without Cabby" do
    subscribe
    perform :seen
    subscribe

    assert_equal({ "last_seen" => nil }, transmissions.last)
  end

  test "what unsubscribe sets, no later call of the subscription reads" do
    subscribe
    unsubscribe
    subscribe
    perform :speak

    assert_equal({ "closed" => nil }, transmissions.last)
  end
end

class WhisperChannelChecksTest < ActionCable::Channel::TestCase
  tests WhisperChannel

  test "stream_from with whisper: true passes the check" do
    subscribe room: "lobby", whisper: true

    assert_has_stream "typing_lobby"
  end
end

class LookupChecksTest < ActionCable::Channel::TestCase
  tests InstanceVariableChannel

  test "a method the check cannot look up is skipped, and the call runs" do
    subscribe room: "lobby"
    InstanceVariableChannel.define_singleton_method(:instance_method) { |*| raise NameError, "gone" }
    begin
      perform :recall
    ensure
      InstanceVariableChannel.singleton_class.remove_method(:instance_method)
    end

    assert_equal({ "room" => nil }, transmissions.last)
  end
end

class ChatChannelChecksTest < ActionCable::Channel::TestCase
  tests ChatChannel

  test "a channel with state_attr_accessor, through each kind of call" do
    stub_connection current_user: User.find(1)
    subscribe room: "lobby"
    perform :speak, text: "hi"
    perform :follow, room: "other"
    perform :leave, room: "other"
    unsubscribe

    assert_equal({ "text" => "hi", "room" => "lobby", "user" => "alice" }, transmissions.last)
  end
end

# What Cabby calls: each command on a new instance.
class RpcChecksTest < ActionDispatch::IntegrationTest
  IVARS = { channel: "InstanceVariableChannel", room: "lobby" }.to_json.freeze
  ALICE = '{"current_user":{"_cabby_gid":"gid://dummy/User/1"}}'.freeze

  test "periodically: the subscription answers an error" do
    answer = command("subscribe", identifier("TickerChannel"), identifiers: "{}")

    assert_equal RpcHelpers::STATUS[:error], answer["status"]
    assert_match(/\ATickerChannel: `periodically`/, answer["error_msg"])
  end

  test "a stream callback: the subscription answers an error and starts no stream" do
    answer = command("subscribe", identifier("StreamCallbackChannel", kind: "block"), identifiers: "{}")

    assert_equal RpcHelpers::STATUS[:error], answer["status"]
    assert_equal [], answer["streams"]
    assert_match(/\AStreamCallbackChannel: A stream callback does not run/, answer["error_msg"])
  end

  test "an instance variable from the subscription, read in an action: the action answers an error" do
    assert_equal RpcHelpers::STATUS[:success], command("subscribe", IVARS, identifiers: "{}")["status"]
    answer = command("message", IVARS, identifiers: "{}", data: { action: "recall" })

    assert_equal RpcHelpers::STATUS[:error], answer["status"]
    assert_match(/\AInstanceVariableChannel#recall reads @room/, answer["error_msg"])
  end

  test "an action that sets what it reads answers" do
    command("subscribe", IVARS, identifiers: "{}")
    answer = command("message", IVARS, identifiers: "{}", data: { action: "shout_room" })

    assert_equal RpcHelpers::STATUS[:success], answer["status"], answer["error_msg"]
  end

  # The gem's own keyword and state: the checks let both through, and note neither as the app's.
  test "whispers and presence from a channel work with the checks" do
    whisper = command("subscribe", identifier("WhisperChannel", room: "lobby", whisper: true), identifiers: ALICE)

    assert_equal RpcHelpers::STATUS[:success], whisper["status"], whisper["error_msg"]
    assert_equal({ "$w" => "typing_lobby" }, whisper["env"]["istate"])

    room = identifier("PresenceChannel", room: "lobby")
    joined = command("subscribe", room, identifiers: ALICE)
    left = command("message", room, identifiers: ALICE, data: { action: "leave" })

    assert_equal [RpcHelpers::STATUS[:success]] * 2, [joined["status"], left["status"]], left["error_msg"]
    assert_equal(%w[join leave], [joined, left].map { |answer| answer["presence"]["type"] })
  end

  test "Turbo's channel subscribes" do
    id = identifier("Turbo::StreamsChannel", signed_stream_name: Turbo::StreamsChannel.signed_stream_name("room"))
    answer = command("subscribe", id, identifiers: "{}")

    assert_equal RpcHelpers::STATUS[:success], answer["status"], answer["error_msg"]
  end

  test "RuboCop is not loaded" do
    refute defined?(RuboCop)
  end
end
