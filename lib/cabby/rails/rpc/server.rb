module Cabby
  module Rails
    class RPC
      # What connections and channels see as their server during one call: the app's config and
      # logger, with work run at once and subscriptions recorded for the answer.
      class Server
        attr_reader :pubsub, :event_loop, :worker_pool

        def initialize(app_server = ::ActionCable.server)
          @app_server = app_server
          @pubsub = PubSub.new
          @event_loop = EventLoop.new
          @worker_pool = WorkerPool.new
        end

        def config = @app_server.config

        def logger = @app_server.logger

        def mutex = @app_server.mutex

        # The server tracks connections; there is nothing to register in the app.
        def add_connection(_connection) = nil

        def remove_connection(_connection) = nil

        # Notes streams started and stopped, in order, so the answer reflects where the
        # subscription ends up.
        class PubSub
          attr_reader :streams, :stopped_streams

          def initialize
            @streams = []
            @stopped_streams = []
            @stop_all = false
          end

          def subscribe(stream, _handler = nil, success = nil)
            stream = stream.to_s
            @stopped_streams.delete(stream)
            @streams << stream unless @streams.include?(stream)
            success&.call
          end

          def unsubscribe(stream, _handler = nil)
            stream = stream.to_s
            @streams.delete(stream)
            @stopped_streams << stream unless @stopped_streams.include?(stream)
          end

          def stop_all
            @stop_all = true
          end

          def stop_all? = @stop_all
        end

        class EventLoop
          # Periodic timers need a long-lived process; a timer here never fires.
          module NullTimer
            def self.shutdown = nil
          end

          def post(task = nil, &block) = (task || block).call

          def timer(_interval) = NullTimer
        end

        class WorkerPool
          def async_invoke(receiver, method, *, **, &) = receiver.send(method, *, &)

          def async_exec(receiver, *, **, &) = receiver.instance_exec(*, &)

          alias invoke async_invoke
        end
      end
    end
  end
end
