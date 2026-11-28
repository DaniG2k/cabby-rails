require "test_helper"
require "securerandom"
require "support/end_to_end"
require "support/rpc_calls"

# Turbo Streams with no setup: the signed name from turbo_stream_from, through the app's
# Turbo::StreamsChannel, or through the server alone with --turbo_streams.
class TurboEndToEndTest < ActiveSupport::TestCase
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

  test "turbo_stream_from and broadcast_append_to through the app's Turbo::StreamsChannel" do
    start_cabby_with
    client, identifier = turbo_subscriber

    assert_equal 1, @calls.count("command"), "the app confirmed the subscription"
    broadcast_and_check(client, identifier)
  end

  test "with --turbo_streams the server confirms the subscription itself" do
    # The key the gem gave Turbo at boot (the dummy app's turbo_streams_secret).
    start_cabby_with("--turbo_streams", "--turbo_streams_secret=#{Turbo.signed_stream_verifier_key}")
    client, identifier = turbo_subscriber

    assert_equal 0, @calls.count("command"), "the app was asked about the subscription"
    broadcast_and_check(client, identifier)
  end

  private

  def start_cabby_with(*flags)
    @cabby = CabbyServer.new("--rpc_host=#{@app.rpc_url}", "--secret=#{@secret}", "--broadcast_adapter=http",
                             *flags).start
    Cabby.config = Cabby::Config.new("CABBY_SECRET" => @secret, "CABBY_BROADCAST_URL" => @cabby.broadcast_url)
  end

  # What a browser does with the page: the signed name in <turbo-cable-stream-source>.
  def turbo_subscriber
    page = Net::HTTP.get(URI(@app.url("/turbo")))
    signed = CGI.unescapeHTML(page[/signed-stream-name="([^"]+)"/, 1])
    client = connect(user_id: 1)
    identifier = { channel: "Turbo::StreamsChannel", signed_stream_name: signed }.to_json
    client.subscribe(identifier)

    assert_equal "confirm_subscription", client.receive&.fetch("type")
    [client, identifier]
  end

  def broadcast_and_check(client, identifier)
    Turbo::StreamsChannel.broadcast_append_to("room", target: "messages", html: "<p>hi</p>")

    message = client.receive

    assert_equal identifier, message["identifier"]
    assert_equal '<turbo-stream action="append" target="messages"><template><p>hi</p></template></turbo-stream>',
                 message["message"]
  end
end
