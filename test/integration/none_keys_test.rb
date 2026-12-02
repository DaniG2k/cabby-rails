require "test_helper"
require "support/cabby_server"
require "support/ws_client"

# `none` turns a stream key off on the real server and in the gem alike: the server rejects the
# names the application secret signs, and the gem has no key to sign them with.
class NoneKeysTest < Minitest::Test
  SECRET = "app-secret".freeze

  def setup
    skip CabbyServer.skip_message unless CabbyServer.bin
  end

  def teardown
    @client&.close
    @cabby&.stop
  end

  def test_streams_secret_none
    config = Cabby::Config.new("CABBY_SECRET" => SECRET, "CABBY_STREAMS_SECRET" => "none")
    start_cabby("--streams_secret=none")

    assert_nil config.streams_key
    assert_equal "reject_subscription", subscribe("$pubsub", Cabby::SignedStreams.sign("room", SECRET))
  end

  def test_turbo_streams_secret_none
    config = Cabby::Config.new("CABBY_SECRET" => SECRET, "CABBY_TURBO_STREAMS_SECRET" => "none")
    start_cabby("--turbo_streams", "--turbo_streams_secret=none")

    assert_nil config.turbo_streams_key
    assert_equal "reject_subscription", subscribe("Turbo::StreamsChannel", Cabby::SignedStreams.sign("room", SECRET))
    assert_equal "confirm_subscription", subscribe("$pubsub", Cabby::SignedStreams.sign("room", config.streams_key))
  end

  private

  def start_cabby(*flags)
    @cabby = CabbyServer.new("--norpc", "--noauth", "--secret=#{SECRET}", "--broadcast_adapter=http", *flags).start
    @client = WsClient.new(@cabby.ws_url)

    assert_equal "welcome", @client.receive&.fetch("type"), @cabby.log_text
  end

  # The type of the server's answer to a subscription to `signed` on `channel`.
  def subscribe(channel, signed)
    @client.subscribe({ channel: channel, signed_stream_name: signed }.to_json)
    @client.receive&.fetch("type")
  end
end
