module Cabby
  module Broadcast
    # `--broadcast_adapter=nats`: PUBLISH on the server's NATS subject, flushed so a broadcast
    # that did not reach NATS raises.
    class NATS
      attr_reader :servers, :subject

      def self.from_config(config)
        new(servers: config.nats_servers.split(",").map(&:strip), subject: config.nats_channel,
            timeout: config.broadcast_read_timeout)
      end

      def initialize(servers:, subject:, timeout:)
        Broadcast.require_library("nats/client", "nats-pure", "nats")
        @servers = servers
        @subject = subject
        @timeout = timeout
        @lock = Mutex.new
      end

      def broadcast(json)
        nats = client
        nats.publish(@subject, json)
        nats.flush(@timeout)
        nil
      rescue ::NATS::IO::Error, SystemCallError => e
        shutdown
        raise BroadcastError, "Cabby broadcast through NATS failed: #{e.message.presence || e.class}"
      end

      def shutdown
        connection = @lock.synchronize { @client.tap { @client = nil } }
        connection&.close
      end

      private

      def client
        @lock.synchronize do
          @client ||= ::NATS.connect(servers: @servers, reconnect: false, connect_timeout: @timeout)
        end
      end
    end
  end
end
