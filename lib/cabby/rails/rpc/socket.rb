module Cabby
  module Rails
    class RPC
      # What a connection writes to: it keeps the transmissions for the answer instead of a
      # WebSocket, and carries the Rack env built from the request's url and headers.
      class Socket
        attr_reader :env, :transmissions

        def initialize(env)
          @env = env
          @transmissions = []
          @closed = false
        end

        def possible? = true

        def alive? = !@closed

        def closed? = @closed

        # Like a closed WebSocket, a closed socket drops what is sent after the close.
        def transmit(data)
          @transmissions << data unless @closed
          nil
        end

        def close(*)
          @closed = true
        end

        def protocol = Compat::PROTOCOL

        def rack_response = nil
      end
    end
  end
end
