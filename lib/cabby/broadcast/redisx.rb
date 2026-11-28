require "cabby/broadcast/redis_connection"

module Cabby
  module Broadcast
    # `--broadcast_adapter=redisx`: an entry with the field `payload` on the server's Redis
    # stream, read by the server's consumer group (the Redis form the server recommends).
    class Redisx
      attr_reader :stream

      def self.from_config(config) = new(url: config.redis_url, stream: config.redisx_stream)

      def initialize(url:, stream:, library: nil)
        @stream = stream
        @connection = RedisConnection.new(url, "redisx", library: library)
      end

      def broadcast(json)
        @connection.call("XADD", @stream, "*", "payload", json)
        nil
      end

      def shutdown = @connection.close
    end
  end
end
