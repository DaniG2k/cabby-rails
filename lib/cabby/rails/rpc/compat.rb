module Cabby
  module Rails
    class RPC
      # Every Action Cable internal the bridge relies on, in one place. Rails 8.0 and 8.1
      # agree on all of them.
      module Compat
        WELCOME = ::ActionCable::INTERNAL[:message_types][:welcome]
        REJECTION = ::ActionCable::INTERNAL[:message_types][:rejection]
        UNAUTHORIZED = ::ActionCable::INTERNAL[:disconnect_reasons][:unauthorized]
        PROTOCOL = ::ActionCable::INTERNAL[:protocols].first

        module_function

        # Connection::Base wraps its socket in @websocket and sends every transmission through it.
        def attach_socket(connection, socket)
          connection.instance_variable_set(:@websocket, socket)
        end

        def rejected?(channel) = channel.send(:subscription_rejected?) ? true : false

        def periodic_timers?(channel_class) = channel_class.periodic_timers.any?

        # The names of the streams the channel instance started, in order: Action Cable keeps
        # them as a Hash of name to handler, its channel test stub as an Array of names.
        def streams(channel)
          streams = channel.send(:streams)
          streams.is_a?(Hash) ? streams.keys : streams
        end
      end
    end
  end
end
