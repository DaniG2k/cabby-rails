require "test_helper"
require "support/cabby_server"
require "support/capture_rpc"
require "support/ws_client"

# The bearer the real server sends is the one Cabby::Config computes from the same settings.
class ServerSecretsTest < Minitest::Test
  def setup
    skip CabbyServer.skip_message unless CabbyServer.bin
    @rpc = CaptureRpc.new
  end

  def teardown
    @client&.close
    @cabby&.stop
    @rpc&.stop
  end

  def test_the_bearer_derived_from_the_secret_alone
    authorization = authorization_sent_by("--secret=only-the-secret")

    expected = Cabby::Config.new("CABBY_SECRET" => "only-the-secret").rpc_bearer

    assert_equal "Bearer #{expected}", authorization
  end

  def test_an_explicit_http_rpc_secret
    authorization = authorization_sent_by("--secret=app-secret", "--http_rpc_secret=explicit-rpc")

    expected = Cabby::Config.new("CABBY_SECRET" => "app-secret", "CABBY_HTTP_RPC_SECRET" => "explicit-rpc").rpc_bearer

    assert_equal "Bearer explicit-rpc", authorization
    assert_equal "explicit-rpc", expected
  end

  def test_an_http_rpc_secret_of_none_sends_no_bearer
    authorization = authorization_sent_by("--secret=app-secret", "--http_rpc_secret=none")

    assert_nil authorization
    assert_nil Cabby::Config.new("CABBY_SECRET" => "app-secret", "CABBY_HTTP_RPC_SECRET" => "none").rpc_bearer
  end

  private

  def authorization_sent_by(*flags)
    @cabby = CabbyServer.new("--rpc_host=#{@rpc.url}/_cabby", "--broadcast_adapter=http", *flags).start
    @client = WsClient.new(@cabby.ws_url)
    request = @rpc.next_request

    refute_nil request, "cabby made no RPC call:\n#{@cabby.log_text}"
    assert_equal "/_cabby/connect", request.path
    request.headers["authorization"]
  end
end
