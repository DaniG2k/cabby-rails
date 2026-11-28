module Cabby
  module Rails
    class RPC
      # A channel built for one call does not know the streams it started in earlier calls, so
      # stopping them is recorded here for the server, which does know them.
      module ChannelStreams
        def stop_stream_from(broadcasting)
          super
          connection.server.pubsub.unsubscribe(broadcasting)
        end

        def stop_all_streams
          super
          connection.server.pubsub.stop_all
        end
      end
    end
  end
end
