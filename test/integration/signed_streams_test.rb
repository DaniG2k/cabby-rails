require "test_helper"
require "securerandom"
require "support/end_to_end"
require "support/rpc_calls"

# The server's signed streams channel: the server checks the name itself, with no RPC call.
class SignedStreamsEndToEndTest < ActiveSupport::TestCase
  include EndToEnd

  setup do
    skip CabbyServer.skip_message unless CabbyServer.bin
    @previous_config = Cabby.config
    @app = AppServer.new.start
    @clients = []
    secret = SecureRandom.hex(16)
    @cabby = CabbyServer.new("--rpc_host=#{@app.rpc_url}", "--secret=#{secret}", "--broadcast_adapter=http").start
    Cabby.config = Cabby::Config.new("CABBY_SECRET" => secret, "CABBY_BROADCAST_URL" => @cabby.broadcast_url)
    @calls = RpcCalls.new
  end

  teardown do
    @calls&.stop
    @clients&.each(&:close)
    @cabby&.stop
    @app&.stop
    Cabby.config = @previous_config if @previous_config
  end

  test "a name from Cabby.sign_stream subscribes with no RPC command and receives a broadcast" do
    client = connect(user_id: 1)
    identifier = { channel: "$pubsub", signed_stream_name: Cabby.sign_stream("room-7") }.to_json

    client.subscribe(identifier)

    assert_equal({ "identifier" => identifier, "type" => "confirm_subscription" }, client.receive)

    Cabby.broadcast("room-7", { text: "signed" })

    assert_equal({ "identifier" => identifier, "message" => { "text" => "signed" } }, client.receive)
    assert_equal 1, @calls.count("connect")
    assert_equal 0, @calls.count("command"), "the app was asked about the subscription"
  end

  test "a tampered name is rejected" do
    client = connect(user_id: 1)
    signed = Cabby.sign_stream("room-7")
    tampered = "#{["\"room-8\""].pack("m0")}--#{signed.split("--").last}"
    identifier = { channel: "$pubsub", signed_stream_name: tampered }.to_json

    client.subscribe(identifier)

    assert_equal({ "identifier" => identifier, "type" => "reject_subscription" }, client.receive)
    assert_equal 0, @calls.count("command")
  end
end
