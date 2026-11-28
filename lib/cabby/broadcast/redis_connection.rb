module Cabby
  module Broadcast
    # One connection to Redis through the client gem the app has: redis-client (which the redis
    # gem 5 and later use), or the redis gem.
    class RedisConnection
      def initialize(url, broadcaster, library: nil)
        @url = url
        @library = library || detect(broadcaster)
        @lock = Mutex.new
      end

      def call(*command)
        @lock.synchronize { client.call(*command) }
      rescue *errors => e
        @lock.synchronize { reset }
        raise BroadcastError, "Cabby broadcast through Redis failed: #{e.message}"
      end

      def close = @lock.synchronize { reset }

      private

      def detect(broadcaster)
        require "redis-client"
        :redis_client
      rescue LoadError
        Broadcast.require_library("redis", "redis-client (or redis)", broadcaster)
        :redis
      end

      def client
        @client ||=
          if @library == :redis_client
            ::RedisClient.config(url: @url).new_client
          else
            require "redis"
            ::Redis.new(url: @url)
          end
      end

      def reset
        @client&.close
        @client = nil
      end

      def errors
        list = [SystemCallError, IOError]
        list << ::RedisClient::Error if defined?(::RedisClient::Error)
        list << ::Redis::BaseError if defined?(::Redis::BaseError)
        list
      end
    end
  end
end
