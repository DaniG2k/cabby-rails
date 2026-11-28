require "test_helper"
require "support/service_end_to_end"
require "support/redis_server"

class BroadcastRedisTest < ActiveSupport::TestCase
  include ServiceEndToEnd

  setup do
    skip RedisServer.skip_message unless RedisServer.bin
    @service = RedisServer.new.start
    require "redis-client"
    @redis = RedisClient.config(url: @service.url).new_client
  end

  teardown { @redis&.close }

  test "redisx: a broadcast through the server's stream arrives" do
    start_cabby(["--broadcast_adapter=redisx", "--redis_url=#{@service.url}", "--redisx_stream=#{@name}"],
                "CABBY_BROADCAST_ADAPTER" => "redisx", "CABBY_REDIS_URL" => @service.url,
                "CABBY_REDISX_STREAM" => @name)
    # The server reads from its consumer group, created at the end of the stream.
    wait_until("the server's consumer group") { consumer_groups.any? }
    client = subscribed_client(user_id: 1)

    ActionCable.server.broadcast("chat_lobby", { text: "through a stream" })

    assert_equal({ "text" => "through a stream" }, client.receive["message"])
  end

  test "redis: a broadcast through the server's pub/sub channel arrives" do
    start_cabby(["--broadcast_adapter=redis", "--redis_url=#{@service.url}", "--redis_channel=#{@name}"],
                "CABBY_BROADCAST_ADAPTER" => "redis", "CABBY_REDIS_URL" => @service.url,
                "CABBY_REDIS_CHANNEL" => @name)
    wait_until("the server's subscription") { @redis.call("PUBSUB", "NUMSUB", @name).last.to_i.positive? }
    client = subscribed_client(user_id: 1)

    ActionCable.server.broadcast("chat_lobby", { text: "through pub/sub" })

    assert_equal({ "text" => "through pub/sub" }, client.receive["message"])
  end

  private

  def consumer_groups
    @redis.call("XINFO", "GROUPS", @name)
  rescue RedisClient::CommandError
    []
  end
end
