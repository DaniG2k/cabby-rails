require "test_helper"
require "securerandom"
require "support/end_to_end"
require "support/rpc_calls"

# A token from Cabby.jwt identifies the client to a real cabby with no call to the app's connect;
# channels then see the identifiers in the token.
class JwtEndToEndTest < ActiveSupport::TestCase
  include EndToEnd

  setup do
    skip CabbyServer.skip_message unless CabbyServer.bin
    @previous_config = Cabby.config
    @app = AppServer.new.start
    @clients = []
    @secret = SecureRandom.hex(16)
    @calls = RpcCalls.new
  end

  teardown do
    @calls&.stop
    @clients&.each(&:close)
    @cabby&.stop
    @app&.stop
    Cabby.config = @previous_config if @previous_config
  end

  test "a token in ?jid= connects without connect, and subscribed and actions see its identifiers" do
    start_cabby
    client = token_client(Cabby.jwt(current_user: User.find(2), tenant: "acme"))

    assert_equal "welcome", client.receive&.fetch("type"), @cabby.log_text
    greeted = { channel: "ChatChannel", room: "lobby", greet: true }.to_json
    client.subscribe(greeted)

    assert_equal({ "greeting" => "hello bob" }, client.receive["message"])
    assert_equal "confirm_subscription", client.receive["type"]
    client.perform(greeted, "speak", text: "hi")

    assert_equal({ "text" => "hi", "room" => "lobby", "user" => "bob" }, client.receive["message"])
    client.perform(greeted, "identity")

    assert_equal({ "tenant" => "acme", "tenant_class" => "String" }, client.receive["message"])
    assert_equal 0, @calls.count("connect"), "the app's connect was called"
    assert_empty Events.named(:connect)
  end

  test "the token in the X-JID header, and a jwt_secret of its own" do
    start_cabby("--jwt_secret=tokens-only")
    Cabby.config.jwt_secret = "tokens-only"
    client = WsClient.new(@cabby.ws_url, headers: { "X-JID" => Cabby.jwt(current_user: User.find(1)) })
    @clients << client

    assert_equal "welcome", client.receive&.fetch("type"), @cabby.log_text
    client.subscribe(CHAT)

    assert_equal "confirm_subscription", client.receive["type"]
    client.perform(CHAT, "speak", text: "hi")

    assert_equal "alice", client.receive.dig("message", "user")
    assert_equal 0, @calls.count("connect")
  end

  test "an expired token is answered with token_expired" do
    start_cabby
    token = travel_to(2.hours.ago) { Cabby.jwt(current_user: User.find(1)) }

    assert_refused token_client(token), "token_expired"
  end

  test "a token signed with another key is refused" do
    start_cabby("--jwt_secret=the-server-key")
    Cabby.config.jwt_secret = "another-key"

    assert_refused token_client(Cabby.jwt(current_user: User.find(1))), "unauthorized"
  end

  private

  def start_cabby(*flags)
    @cabby = CabbyServer.new("--rpc_host=#{@app.rpc_url}", "--secret=#{@secret}", "--broadcast_adapter=http",
                             *flags).start
    Cabby.config = Cabby::Config.new("CABBY_SECRET" => @secret, "CABBY_BROADCAST_URL" => @cabby.broadcast_url)
  end

  def token_client(token)
    WsClient.new("#{@cabby.ws_url}?jid=#{token}").tap { |client| @clients << client }
  end

  def assert_refused(client, reason)
    assert_equal({ "type" => "disconnect", "reason" => reason, "reconnect" => false }, client.receive,
                 @cabby.log_text)
    assert client.closed?, "the server kept the connection open"
    assert_equal 0, @calls.count("connect")
  end
end
