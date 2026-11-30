module Cabby
  module Rails
    # View helpers, included in Action View.
    module Helper
      # A signed name for the server's `$pubsub` channel, for a client to subscribe with
      # `{ channel: "$pubsub", signed_stream_name: ... }`.
      def cabby_signed_stream_name(name) = Cabby.sign_stream(name)

      # `action_cable_meta_tag` with a token from `Cabby.jwt(**identifiers)` in the URL's query
      # (the jwt_param setting names it), so the server identifies the client without calling
      # the app's connect.
      def action_cable_with_jwt_meta_tag(**identifiers)
        url = ::ActionCable.server.config.url || ::ActionCable.server.config.mount_path ||
              raise(ConfigurationError, "no Action Cable URL: set the url setting or config.action_cable.url")
        query = { Cabby.config.jwt_param => Cabby.jwt(**identifiers) }.to_query
        tag.meta(name: "action-cable-url", content: "#{url}#{url.include?("?") ? "&" : "?"}#{query}")
      end

      # The token alone, in `<meta name="cabby-token">`, for a client that sends it another way
      # (the browser client sends it as a WebSocket subprotocol).
      def cabby_token_meta_tag(**identifiers) = tag.meta(name: "cabby-token", content: Cabby.jwt(**identifiers))
    end
  end
end
