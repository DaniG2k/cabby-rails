require "test_helper"
require "support/recording_broadcaster"

# to_others: and exclude_socket: on Action Cable's broadcasts, and broadcasting_to_others for
# broadcasts made through other code (Turbo): the server skips that client.
class BroadcastOptionsTest < ActionDispatch::IntegrationTest
  setup do
    @previous = Cabby.config
    Cabby.config = Cabby::Config.new({})
    @recorder = RecordingBroadcaster.new
    Cabby.broadcaster = @recorder
  end

  teardown { Cabby.config = @previous }

  test "to_others: true on ActionCable.server.broadcast skips the current session" do
    Cabby::Rails.with_sid("sid-1") do
      ActionCable.server.broadcast("chat_lobby", { text: "hi" }, to_others: true)
      ActionCable.server.broadcast("chat_lobby", { text: "all" })
    end

    assert_equal [{ "exclude_socket" => "sid-1" }, nil], @recorder.payloads.pluck("meta")
    assert_equal ['{"text":"hi"}', '{"text":"all"}'], @recorder.payloads.pluck("data")
  end

  test "to_others: true with no current session reaches everyone" do
    ActionCable.server.broadcast("chat_lobby", { text: "hi" }, to_others: true)

    assert_equal [nil], @recorder.payloads.pluck("meta")
  end

  test "exclude_socket: names the session to skip" do
    Cabby::Rails.with_sid("sid-1") do
      ActionCable.server.broadcast("chat_lobby", "x", exclude_socket: "sid-9")
      ActionCable.server.broadcast("chat_lobby", "x", exclude_socket: "sid-9", to_others: true)
    end

    assert_equal [{ "exclude_socket" => "sid-9" }] * 2, @recorder.payloads.pluck("meta")
  end

  test "a channel's broadcast_to, on the class and on an instance" do
    user = User.find(1)
    Cabby::Rails.with_sid("sid-1") do
      UserChannel.broadcast_to(user, { note: "class" }, to_others: true)
      UserChannel.allocate.broadcast_to(user, { note: "instance" }, exclude_socket: "sid-2")
      UserChannel.broadcast_to(user, { note: "all" })
    end

    assert_equal [UserChannel.broadcasting_for(user)] * 3, @recorder.payloads.pluck("stream")
    assert_equal [{ "exclude_socket" => "sid-1" }, { "exclude_socket" => "sid-2" }, nil],
                 @recorder.payloads.pluck("meta")
  end

  test "Action Cable's coder: still applies" do
    ActionCable.server.broadcast("chat_lobby", '{"raw":true}', coder: nil, to_others: true)

    assert_equal ['{"raw":true}'], @recorder.payloads.pluck("data")
  end

  test "broadcasting_to_others covers Turbo's broadcasts, and ends with the block" do
    Cabby::Rails.with_sid("sid-1") do
      Cabby::Rails.broadcasting_to_others do
        Turbo::StreamsChannel.broadcast_append_to("room", target: "messages", html: "<p>hi</p>")
      end
      Turbo::StreamsChannel.broadcast_remove_to("room", target: "message_1")
    end
    Cabby::Rails.broadcasting_to_others(socket_id: "sid-3") { ActionCable.server.broadcast("room", "x") }

    assert_equal [{ "exclude_socket" => "sid-1" }, nil, { "exclude_socket" => "sid-3" }],
                 @recorder.payloads.pluck("meta")
    assert_nil Cabby::Rails.excluded_socket
  end

  test "the exclusion ends when the block raises" do
    assert_raises(RuntimeError) { Cabby::Rails.broadcasting_to_others(socket_id: "sid-1") { raise "boom" } }

    assert_nil Cabby::Rails.excluded_socket
  end

  test "with another adapter the options are accepted and the broadcast goes through" do
    received = []
    pubsub = Object.new
    pubsub.define_singleton_method(:broadcast) { |channel, payload| received << [channel, payload] }
    with_pubsub(pubsub) do
      ActionCable.server.broadcast("chat_lobby", { text: "hi" }, to_others: true, exclude_socket: "sid-1")
      UserChannel.broadcast_to(User.find(1), "x", to_others: true)
    end

    assert_equal ["chat_lobby", '{"text":"hi"}'], received.first
    assert_equal 2, received.size
  end

  private

  def with_pubsub(pubsub)
    server = ActionCable.server
    previous = server.pubsub
    server.instance_variable_set(:@pubsub, pubsub)
    yield
  ensure
    server.instance_variable_set(:@pubsub, previous)
  end
end
