require "test_helper"

# The broadcast settings and their defaults, which follow the server's.
class BroadcastConfigTest < Minitest::Test
  # printf "broadcast-cable" | openssl dgst -sha256 -hmac "s3cret"
  BROADCAST_KEY_FOR_S3CRET = "b12500da392cd5dc51962f1b1c0ebf8919e34f0025bf418332ae1b9d13c5bcc7".freeze
  SERVER_NAME = "__anycable__".freeze

  def test_defaults_are_the_servers
    config = Cabby::Config.new({})

    assert_equal "http", config.broadcast_adapter
    assert_equal "public", config.postgres_schema
    assert_equal "cabby_", config.postgres_table_prefix
    assert_equal "redis://localhost:6379", config.redis_url
    assert_equal SERVER_NAME, config.redisx_stream
    assert_equal SERVER_NAME, config.redis_channel
    assert_equal "nats://127.0.0.1:4222", config.nats_servers
    assert_equal SERVER_NAME, config.nats_channel
    assert_in_delta 2.0, config.broadcast_open_timeout
    assert_in_delta 5.0, config.broadcast_read_timeout
  end

  def test_the_servers_environment_variables
    config = Cabby::Config.new(
      "CABBY_BROADCAST_ADAPTER" => "postgres", "CABBY_BROADCAST_URL" => "http://cabby.internal/_broadcast",
      "CABBY_BROADCAST_KEY" => "key", "CABBY_POSTGRES_SCHEMA" => "realtime", "CABBY_POSTGRES_TABLE_PREFIX" => "rt_",
      "CABBY_REDIS_URL" => "redis://redis:6379/1", "CABBY_REDISX_STREAM" => "bx", "CABBY_REDIS_CHANNEL" => "pub",
      "CABBY_NATS_SERVERS" => "nats://a:4222,nats://b:4222", "CABBY_NATS_CHANNEL" => "subject",
      "CABBY_BROADCAST_OPEN_TIMEOUT" => "0.5", "CABBY_BROADCAST_READ_TIMEOUT" => "1.5"
    )

    assert_equal "postgres", config.broadcast_adapter
    assert_equal "http://cabby.internal/_broadcast", config.broadcast_url
    assert_equal "key", config.broadcast_key
    assert_equal "realtime", config.postgres_schema
    assert_equal "rt_", config.postgres_table_prefix
    assert_equal "redis://redis:6379/1", config.redis_url
    assert_equal "bx", config.redisx_stream
    assert_equal "pub", config.redis_channel
    assert_equal "nats://a:4222,nats://b:4222", config.nats_servers
    assert_equal "subject", config.nats_channel
    assert_in_delta 0.5, config.broadcast_open_timeout
    assert_in_delta 1.5, config.broadcast_read_timeout
  end

  def test_redis_url_falls_back_to_redis_url_as_on_the_server
    assert_equal "redis://b:6379", Cabby::Config.new("REDIS_URL" => "redis://b:6379").redis_url
    assert_equal "redis://a:6379",
                 Cabby::Config.new("CABBY_REDIS_URL" => "redis://a:6379", "REDIS_URL" => "redis://b:6379").redis_url
  end

  def test_an_empty_table_prefix_is_allowed
    assert_equal "", Cabby::Config.new("CABBY_POSTGRES_TABLE_PREFIX" => "").postgres_table_prefix
    config = Cabby::Config.new({})
    config.postgres_table_prefix = ""

    assert_equal "", config.postgres_table_prefix
  end

  def test_the_adapter_is_the_first_one_of_a_list_shared_with_the_server
    assert_equal "redisx", Cabby::Config.new("CABBY_BROADCAST_ADAPTER" => " RedisX , http").broadcast_adapter
    config = Cabby::Config.new({})
    config.broadcast_adapter = :nats

    assert_equal "nats", config.broadcast_adapter
  end

  def test_the_broadcast_bearer
    assert_nil Cabby::Config.new({}).broadcast_bearer
    assert_equal BROADCAST_KEY_FOR_S3CRET, Cabby::Config.new("CABBY_SECRET" => "s3cret").broadcast_bearer
    assert_equal "key", Cabby::Config.new("CABBY_SECRET" => "s3cret", "CABBY_BROADCAST_KEY" => "key").broadcast_bearer
    assert_nil Cabby::Config.new("CABBY_SECRET" => "s3cret", "CABBY_BROADCAST_KEY" => "none").broadcast_bearer
  end

  def test_the_default_broadcast_url_follows_the_server
    assert_equal "http://localhost:8090/_broadcast", Cabby::Config.new({}).broadcast_url
    assert_equal "http://localhost:8080/_broadcast", Cabby::Config.new("CABBY_SECRET" => "s").broadcast_url
    assert_equal "http://localhost:8080/_broadcast", Cabby::Config.new("CABBY_BROADCAST_KEY" => "k").broadcast_url
    assert_equal "http://localhost:8090/_broadcast",
                 Cabby::Config.new("CABBY_SECRET" => "s", "CABBY_BROADCAST_KEY" => "none").broadcast_url
  end

  def test_an_explicit_broadcast_url_always_wins
    config = Cabby::Config.new("CABBY_SECRET" => "s", "CABBY_BROADCAST_URL" => "http://elsewhere:9000/b")

    assert_equal "http://elsewhere:9000/b", config.broadcast_url

    config.broadcast_url = "http://code:1/b"

    assert_equal "http://code:1/b", config.broadcast_url
  end
end
