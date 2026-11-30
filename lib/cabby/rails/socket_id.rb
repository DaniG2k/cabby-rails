module Cabby
  module Rails
    # Rack middleware in the app's stack (added by the Railtie): the X-Socket-ID header of a request (the
    # browser client's sessionId) is the current session id while the app handles it, so a
    # broadcast with `to_others: true` skips the browser that sent the request. The value is
    # put back when the request ends; work the request hands to a job does not carry it.
    class SocketId
      HEADER = "HTTP_X_SOCKET_ID".freeze

      def initialize(app)
        @app = app
      end

      def call(env) = Rails.with_sid(env[HEADER].presence) { @app.call(env) }
    end
  end
end
