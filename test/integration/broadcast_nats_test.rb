require "test_helper"
require "support/service_end_to_end"
require "support/nats_server"

class BroadcastNatsTest < ActiveSupport::TestCase
  include ServiceEndToEnd

  setup do
    skip NatsServer.skip_message unless NatsServer.bin
    @service = NatsServer.new.start
  end

  test "a broadcast through the server's NATS subject arrives, and skips an excluded client" do
    start_cabby(["--broadcast_adapter=nats", "--nats_servers=#{@service.url}", "--nats_channel=#{@name}"],
                "CABBY_BROADCAST_ADAPTER" => "nats", "CABBY_NATS_SERVERS" => @service.url,
                "CABBY_NATS_CHANNEL" => @name)
    client, other = lobby_pair

    # NATS keeps no message for a subscriber that is not there yet, and the server's
    # subscription is not visible from outside: send until one arrives.
    received = nil
    wait_until("a broadcast through NATS") do
      ActionCable.server.broadcast("chat_lobby", { text: "through NATS" })
      received = client.receive(timeout: 0.2)
    end

    assert_equal({ "text" => "through NATS" }, received["message"])
    [client, other].each { |c| c.drain(window: 0.3) }
    assert_excluded_through_the_broadcaster(client, other)
  end
end
