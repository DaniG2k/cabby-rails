module Cabby
  module Rails
    # `to_others: true` and `exclude_socket:` on ActionCable.server.broadcast and on a
    # channel's broadcast_to. They become a broadcasting_to_others block around Action Cable's
    # own method, which the cabby adapter reads; another adapter ignores them.
    module BroadcastOptions
      module_function

      # Skips `exclude_socket`, or with `to_others` the current session (none outside a request
      # or RPC call); with neither, an enclosing broadcasting_to_others still applies.
      def around(to_others:, exclude_socket:, &)
        socket = exclude_socket || (Rails.current_sid if to_others)
        socket ? Rails.broadcasting_to_others(socket_id: socket, &) : yield
      end

      module Server
        def broadcast(broadcasting, message, to_others: false, exclude_socket: nil, **)
          BroadcastOptions.around(to_others: to_others, exclude_socket: exclude_socket) do
            super(broadcasting, message, **)
          end
        end
      end

      # For both a channel class's broadcast_to and an instance's.
      module Channel
        def broadcast_to(model, message, to_others: false, exclude_socket: nil)
          BroadcastOptions.around(to_others: to_others, exclude_socket: exclude_socket) { super(model, message) }
        end
      end
    end
  end
end
