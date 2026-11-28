module Cabby
  module Rails
    class RPC
      # POST /disconnect: each subscription's `unsubscribed`, then the connection's `disconnect`.
      class Disconnect < Handler
        private

        def perform
          Identifiers.restore(connection, @payload["identifiers"])
          errors = []
          Array(@payload["subscriptions"]).each do |identifier|
            channel = build_channel(identifier.to_s, channel_state(identifier))
            capture(errors) { channel.unsubscribe_from_channel } if channel
          end
          capture(errors) { connection.disconnect if connection.respond_to?(:disconnect) }

          errors.empty? ? { status: SUCCESS, error_msg: "" } : { status: ERROR, error_msg: errors.first.message }
        rescue StandardError => e
          report(e)
          { status: ERROR, error_msg: e.message }
        end

        # One callback failing must not keep the others from running.
        def capture(errors)
          yield
        rescue StandardError => e
          report(e)
          errors << e
        end

        # The server sends each subscription's state as the JSON of its map.
        def channel_state(identifier)
          state = JSON.parse(@istate[identifier].to_s)
          state.is_a?(Hash) ? state : {}
        rescue JSON::ParserError
          {}
        end
      end
    end
  end
end
