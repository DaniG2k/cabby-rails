require "cabby/broadcast/redis_connection"

module Cabby
  module Broadcast
    # `--broadcast_adapter=redis`: PUBLISH on the server's Redis channel. The server keeps this
    # form for existing setups; it delivers live only (no history), so redisx is preferred.
    class Redis
      attr_reader :channel

      def self.from_config(config) = new(url: config.redis_url, channel: config.redis_channel)

      def initialize(url:, channel:, library: nil)
        @channel = channel
        @connection = RedisConnection.new(url, "redis", library: library)
      end

      def broadcast(json)
        @connection.call("PUBLISH", @channel, json)
        nil
      end

      def shutdown = @connection.close
    end
  end
end
