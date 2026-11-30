require "test_helper"
require "securerandom"
require "support/end_to_end"

# What channel code does when each command is one RPC call on a new channel instance, through
# a real server: what works, and what does not.
class ChannelModelTest < ActiveSupport::TestCase
  include EndToEnd

  IVARS = { channel: "InstanceVariableChannel", room: "lobby" }.to_json.freeze

  setup do
    skip CabbyServer.skip_message unless CabbyServer.bin
    @previous_config = Cabby.config
    @app = AppServer.new.start
    @clients = []
    secret = SecureRandom.hex(16)
    @cabby = CabbyServer.new("--rpc_host=#{@app.rpc_url}", "--secret=#{secret}", "--broadcast_adapter=http").start
    Cabby.config = Cabby::Config.new("CABBY_SECRET" => secret, "CABBY_BROADCAST_URL" => @cabby.broadcast_url)
  end

  teardown do
    @clients&.each(&:close)
    @cabby&.stop
    @app&.stop
    Cabby.config = @previous_config if @previous_config
  end

  test "stream_from with a block: the stream starts, the block never runs, clients get the broadcast as sent" do
    assert_raw_broadcast("block", "callback_block")
  end

  test "stream_from with a callback: the callback never runs" do
    assert_raw_broadcast("callback", "callback_lambda")
  end

  test "stream_for with a block: the block never runs" do
    assert_raw_broadcast("stream_for", StreamCallbackChannel.broadcasting_for(User.find(1)))
  end

  test "coder: ActiveSupport::JSON, the default: clients get the broadcast" do
    assert_raw_broadcast("json_coder", "callback_json_coder")
  end

  test "a custom coder is not applied: clients get the broadcast as sent" do
    assert_raw_broadcast("custom_coder", "callback_custom_coder")
  end

  test "an instance variable set and read in one call works, callbacks included" do
    client = connect(user_id: 1)
    client.subscribe(IVARS)

    assert_equal({ "prepared" => true }, client.receive["message"])
    assert_equal "confirm_subscription", client.receive["type"]

    ActionCable.server.broadcast("ivar_lobby", { text: "hi" })

    assert_equal({ "text" => "hi" }, client.receive["message"], "the stream named from @room")

    2.times do
      client.perform(IVARS, "shout_room")

      assert_equal({ "room" => "LOBBY", "again" => "LOBBY" }, client.receive["message"], "memoized in the call")
    end
  end

  test "an instance variable set in subscribed is nil in a later call" do
    client = subscribed_ivars_client
    client.perform(IVARS, "recall")

    assert_equal({ "room" => nil }, client.receive["message"])
  end

  test "an instance variable does not carry from one action to the next" do
    client = subscribed_ivars_client

    counts = 2.times.map do
      client.perform(IVARS, "count")
      client.receive.dig("message", "count")
    end

    assert_equal [1, 1], counts
  end

  test "a transmission made after the call has answered is lost" do
    client = subscribed_ivars_client
    client.perform(IVARS, "later")

    assert_empty client.drain(window: 1)
  end

  test "an instance variable the connection set in connect is nil in a channel's call" do
    client = subscribed_ivars_client
    client.perform(IVARS, "greeting")

    assert_equal({ "greeting" => nil }, client.receive["message"])
  end

  private

  def subscribed_ivars_client
    client = connect(user_id: 1)
    client.subscribe(IVARS)
    client.receive
    assert_equal "confirm_subscription", client.receive["type"]
    client
  end

  def assert_raw_broadcast(kind, stream)
    identifier = { channel: "StreamCallbackChannel", kind: kind }.to_json
    client = subscribed_client(identifier, user_id: 1)

    ActionCable.server.broadcast(stream, { text: "hi" })

    assert_equal({ "identifier" => identifier, "message" => { "text" => "hi" } }, client.receive)
    assert_empty client.drain
    assert_empty Events.named(:stream_callback)
  end
end
