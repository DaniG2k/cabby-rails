require "action_cable"
require "cabby-rails"

module ActionCable
  module SubscriptionAdapter
    # `adapter: cabby` in config/cable.yml. The Cabby server holds the WebSocket connections and
    # their subscriptions, so this adapter only sends: broadcasts go to the server through the
    # configured broadcaster, and nothing is subscribed in the app's process.
    class Cabby < Base
      def initialize(*)
        super
        ::Cabby::Rails::RemoteConnections.install(server)
      end

      # `payload` is already encoded by Action Cable, so it is sent as it is.
      def broadcast(channel, payload)
        ::Cabby.broadcast(channel, payload)
      end

      def subscribe(_channel, _message_callback, success_callback = nil)
        success_callback&.call
      end

      def unsubscribe(_channel, _message_callback) = nil

      def shutdown = nil
    end
  end
end
