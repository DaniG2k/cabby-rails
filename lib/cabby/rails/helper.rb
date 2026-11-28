module Cabby
  module Rails
    # View helpers, included in Action View.
    module Helper
      # A signed name for the server's `$pubsub` channel, for a client to subscribe with
      # `{ channel: "$pubsub", signed_stream_name: ... }`.
      def cabby_signed_stream_name(name) = Cabby.sign_stream(name)
    end
  end
end
