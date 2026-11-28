require "test_helper"
require "support/redis_server"

# redisx appends to the server's stream; redis publishes on its channel.
class RedisBroadcastTest < Minitest::Test
  JSON_BODY = '{"stream":"chat","data":"hi"}'.freeze

  def setup
    skip RedisServer.skip_message unless RedisServer.bin
    @redis_server = RedisServer.new.start
    require "redis-client"
    @client = RedisClient.config(url: @redis_server.url).new_client
  end

  def teardown
    @broadcaster&.shutdown
    @client&.close
    @redis_server&.stop
  end

  def test_redisx_adds_the_payload_to_the_stream
    require "cabby/broadcast/redisx"
    @broadcaster = Cabby::Broadcast::Redisx.new(url: @redis_server.url, stream: "cabby_test_stream")

    @broadcaster.broadcast(JSON_BODY)

    entries = @client.call("XRANGE", "cabby_test_stream", "-", "+")

    assert_equal([["payload", JSON_BODY]], entries.map { |_id, fields| fields.each_slice(2).to_a.flatten(1) })
  end

  def test_redisx_with_the_redis_gem
    require "cabby/broadcast/redisx"
    @broadcaster = Cabby::Broadcast::Redisx.new(url: @redis_server.url, stream: "with_redis_gem", library: :redis)

    @broadcaster.broadcast(JSON_BODY)

    assert_equal 1, @client.call("XLEN", "with_redis_gem")
  end

  def test_redis_publishes_on_the_channel
    require "cabby/broadcast/redis"
    @broadcaster = Cabby::Broadcast::Redis.new(url: @redis_server.url, channel: "cabby_test_channel")
    received = Queue.new
    subscriber = RedisClient.config(url: @redis_server.url).new_client.pubsub
    subscriber.call("SUBSCRIBE", "cabby_test_channel")
    subscriber.next_event(1)

    @broadcaster.broadcast(JSON_BODY)
    Thread.new { received << subscriber.next_event(2) }.join

    assert_equal ["message", "cabby_test_channel", JSON_BODY], received.pop
  ensure
    subscriber&.close
  end

  def test_a_server_that_is_not_there_is_a_broadcast_error
    require "cabby/broadcast/redisx"
    port = ChildProcess.free_port
    @broadcaster = Cabby::Broadcast::Redisx.new(url: "redis://127.0.0.1:#{port}", stream: "s")

    assert_raises(Cabby::BroadcastError) { @broadcaster.broadcast(JSON_BODY) }
  end

  def test_from_config
    require "cabby/broadcast/redisx"
    require "cabby/broadcast/redis"
    config = Cabby::Config.new("CABBY_REDIS_URL" => @redis_server.url, "CABBY_REDISX_STREAM" => "configured")

    Cabby::Broadcast::Redisx.from_config(config).tap { |b| b.broadcast(JSON_BODY) }.shutdown

    assert_equal 1, @client.call("XLEN", "configured")
    assert_equal Cabby::Config::SERVER_BROADCAST_NAME, Cabby::Broadcast::Redis.from_config(Cabby::Config.new({})).channel
  end
end
