require "test_helper"
require "support/nats_server"

class NatsBroadcastTest < Minitest::Test
  JSON_BODY = '{"stream":"chat","data":"hi"}'.freeze

  def setup
    skip NatsServer.skip_message unless NatsServer.bin
    @nats_server = NatsServer.new.start
    require "nats/client"
    require "cabby/broadcast/nats"
  end

  def teardown
    @broadcaster&.shutdown
    @subscriber&.close
    @nats_server&.stop
  end

  def test_publishes_on_the_subject
    @subscriber = NATS.connect(servers: [@nats_server.url])
    received = Queue.new
    @subscriber.subscribe("cabby_test_subject") { |msg| received << msg.data }
    @subscriber.flush

    @broadcaster = Cabby::Broadcast::NATS.new(servers: [@nats_server.url], subject: "cabby_test_subject", timeout: 2)
    @broadcaster.broadcast(JSON_BODY)

    assert_equal JSON_BODY, received.pop(timeout: 2)
  end

  def test_from_config
    config = Cabby::Config.new("CABBY_NATS_SERVERS" => "#{@nats_server.url},nats://127.0.0.1:1",
                               "CABBY_NATS_CHANNEL" => "configured")
    @broadcaster = Cabby::Broadcast::NATS.from_config(config)

    assert_equal [@nats_server.url, "nats://127.0.0.1:1"], @broadcaster.servers
    assert_equal "configured", @broadcaster.subject
  end

  def test_a_server_that_is_not_there_is_a_broadcast_error
    @broadcaster = Cabby::Broadcast::NATS.new(servers: ["nats://127.0.0.1:#{ChildProcess.free_port}"],
                                              subject: "s", timeout: 1)

    assert_raises(Cabby::BroadcastError) { @broadcaster.broadcast(JSON_BODY) }
  end
end
