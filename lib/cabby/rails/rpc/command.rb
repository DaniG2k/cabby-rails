module Cabby
  module Rails
    class RPC
      # POST /command: subscribe, unsubscribe or message, for one channel of the connection.
      class Command < Handler
        # Warned once per class and process, not per call.
        PERIODIC_WARNINGS = Concurrent::Map.new

        private

        def perform
          @identifier = @payload["identifier"].to_s
          Identifiers.restore(connection, @payload["connection_identifiers"])

          case @payload["command"]
          when "subscribe" then subscribe
          when "unsubscribe" then unsubscribe
          when "message" then message
          else error("unknown command: #{@payload["command"].inspect}")
          end
        rescue StandardError => e
          report(e)
          error(e.message)
        end

        def subscribe
          channel = build_channel(@identifier, @istate)
          return unknown_channel unless channel

          warn_about_periodic_timers(channel.class)
          outcome = run { channel.subscribe_to_channel }
          return error(outcome.message) if outcome.is_a?(Exception)

          # A rejected subscription starts no streams, whatever the channel did before `reject`;
          # neither does one whose `subscribed` raised, even when a handler dealt with it.
          if outcome == :handled || Compat.rejected?(channel)
            return answer(FAILURE, streams: [], stopped_streams: [], stop_streams: true)
          end

          answer(SUCCESS, channel: channel)
        end

        def unsubscribe
          channel = build_channel(@identifier, @istate)
          outcome = channel && run { channel.unsubscribe_from_channel }
          return error(outcome.message) if outcome.is_a?(Exception)

          answer(SUCCESS, stop_streams: true)
        end

        def message
          channel = build_channel(@identifier, @istate)
          return answer(FAILURE, error_msg: not_found_message) unless channel

          data = ActiveSupport::JSON.decode(@payload["data"].to_s)
          return error("message data must be a JSON object") unless data.is_a?(Hash)

          action = (data["action"].presence || "receive").to_s
          return unknown_action(channel, action) unless channel.class.action_methods.include?(action)

          outcome = run { channel.perform_action(data) }
          outcome.is_a?(Exception) ? error(outcome.message) : answer(SUCCESS, channel: channel)
        rescue JSON::ParserError
          error("message data must be a JSON object")
        end

        # Runs app code as Action Cable runs a command: inside the connection's command
        # callbacks, with its rescue_from handlers. Returns nil when the code ran, :handled when
        # a handler dealt with what it raised (the command is complete), or the exception.
        def run(&)
          connection.run_callbacks(:command, &)
          nil
        rescue StandardError => e
          return :handled if connection.rescue_with_handler(e)

          report(e)
          e
        end

        def unknown_channel
          logger.error(not_found_message)
          connection.transmit(identifier: @identifier, type: Compat::REJECTION)
          answer(FAILURE, error_msg: not_found_message, streams: [], stop_streams: true)
        end

        def not_found_message
          params = channel_params(@identifier)
          "Subscription class not found: #{(params && params[:channel]).inspect}"
        end

        def unknown_action(channel, action)
          message = "Unable to process #{channel.class.name}##{action}"
          logger.error(message)
          answer(FAILURE, error_msg: message, transmissions: [])
        end

        def warn_about_periodic_timers(channel_class)
          return unless Compat.periodic_timers?(channel_class)
          return unless PERIODIC_WARNINGS.put_if_absent(channel_class.name, true).nil?

          logger.warn("Cabby: #{channel_class.name} declares periodically timers, which are not run: " \
                      "a channel instance lasts one RPC call.")
        end

        def answer(status, channel: nil, **fields)
          pubsub = server.pubsub
          {
            status: status, disconnect: socket.closed?, stop_streams: pubsub.stop_all?,
            streams: pubsub.streams, stopped_streams: pubsub.stopped_streams,
            transmissions: socket.transmissions, error_msg: "",
            env: { cstate: connection.cabby_state.changes, istate: channel ? channel.cabby_state.changes : {} },
            presence: channel&.cabby_presence # left out when the call neither joined nor left
          }.compact.merge(fields)
        end

        def error(message)
          { status: ERROR, disconnect: false, stop_streams: false, streams: [], stopped_streams: [],
            transmissions: [], error_msg: message, env: { cstate: {}, istate: {} } }
        end
      end
    end
  end
end
