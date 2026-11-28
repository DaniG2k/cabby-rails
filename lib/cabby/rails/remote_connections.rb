module Cabby
  module Rails
    # `ActionCable.server.remote_connections.where(...).disconnect` as the server's disconnect
    # command. The server matches the identifiers string byte for byte, so it is built with
    # `Identifiers.encode`, as /connect built it.
    class RemoteConnections < ::ActionCable::RemoteConnections
      def self.install(server)
        server.extend(ServerExtension) unless server.is_a?(ServerExtension)
      end

      # Given to the app's Action Cable server, whose `remote_connections` and `disconnect`
      # then reach Cabby.
      module ServerExtension
        # Not @remote_connections: that one holds the server's own object.
        def remote_connections
          @cabby_remote_connections ||= Cabby::Rails::RemoteConnections.new(self) # rubocop:disable Naming/MemoizedInstanceVariableName
        end
      end

      def where(identifiers)
        RemoteConnection.new(server, identifiers)
      end

      # Action Cable's own checks apply: every declared identifier must be given (nil
      # explicitly), as a string the server has no session for would disconnect nobody.
      class RemoteConnection < ::ActionCable::RemoteConnections::RemoteConnection
        def disconnect(reconnect: true)
          values = identifiers.to_h { |name| [name, instance_variable_get(:"@#{name}")] }
          ::Cabby.disconnect(Identifiers.encode(values), reconnect: reconnect)
        end
      end
    end
  end
end
