require "test_helper"
require "securerandom"
require "support/end_to_end"

# The app's own broadcasts, through adapter: cabby and the HTTP broadcaster, reach clients of a
# real cabby.
class BroadcastHttpTest < ActiveSupport::TestCase
  include EndToEnd

  setup do
    skip CabbyServer.skip_message unless CabbyServer.bin
    @previous_config = Cabby.config
    @app = AppServer.new.start
    @clients = []
  end

  teardown do
    @clients&.each(&:close)
    @cabby&.stop
    @app&.stop
    Cabby.config = @previous_config if @previous_config
  end

  test "ActionCable.server.broadcast and broadcast_to, with the key derived from the secret" do
    secret = SecureRandom.hex(16)
    start(secret: secret, flags: ["--secret=#{secret}"])
    chat = subscribed_client(user_id: 1)
    mine = subscribed_client({ channel: "UserChannel" }.to_json, user_id: 1)

    ActionCable.server.broadcast("chat_lobby", { text: "to the room" })
    UserChannel.broadcast_to(User.find(1), { text: "to alice" })

    assert_equal({ "text" => "to the room" }, chat.receive["message"])
    assert_equal({ "text" => "to alice" }, mine.receive["message"])
  end

  test "exclude_socket skips the sender" do
    secret = SecureRandom.hex(16)
    start(secret: secret, flags: ["--secret=#{secret}"])
    sender = subscribed_client(user_id: 1)
    other = subscribed_client(user_id: 2)

    sender.perform(CHAT, "shout", text: "hello all")

    assert_equal({ "text" => "hello all" }, other.receive["message"])
    sync(sender)

    assert_empty sender.drain(window: 0.3), "the sender got its own broadcast"
  end

  test "an explicit broadcast key" do
    secret = SecureRandom.hex(16)
    key = SecureRandom.hex(8)
    start(secret: secret, broadcast_key: key, flags: ["--secret=#{secret}", "--broadcast_key=#{key}"])
    client = subscribed_client(user_id: 1)

    Cabby.broadcast("chat_lobby", { text: "keyed" })

    assert_equal({ "text" => "keyed" }, client.receive["message"])

    Cabby.config.broadcast_key = "wrong"
    Cabby.broadcaster = nil
    error = assert_raises(Cabby::BroadcastError) { Cabby.broadcast("chat_lobby", "x") }
    assert_equal 401, error.status
  end

  test "unsecured broadcasts on a port of their own" do
    start(secret: nil, separate_broadcast_port: true)
    client = subscribed_client(user_id: 1)

    Cabby.broadcast("chat_lobby", { text: "open" })

    assert_equal({ "text" => "open" }, client.receive["message"])
  end

  private

  def start(secret:, broadcast_key: nil, flags: [], separate_broadcast_port: false)
    @cabby = CabbyServer.new("--rpc_host=#{@app.rpc_url}", "--broadcast_adapter=http", *flags,
                             separate_broadcast_port: separate_broadcast_port).start
    config = Cabby::Config.new({})
    config.secret = secret
    config.broadcast_key = broadcast_key
    config.broadcast_url = @cabby.broadcast_url
    Cabby.config = config
  end
end
