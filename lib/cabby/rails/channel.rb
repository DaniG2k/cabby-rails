module Cabby
  module Rails
    # Whispers on a channel's streams. The server keeps the stream in the channel's state
    # between calls, under a key of its own; outside a Cabby call (Action Cable's own server,
    # channel tests) the streams start as usual and nothing else happens.
    module Channel
      WHISPER_STREAM = "$w".freeze

      # With `whisper: true`, a subscriber's whispers go to the stream's other subscribers. A
      # subscription has one whisper stream: the last one asked for.
      def stream_from(broadcasting, callback = nil, whisper: false, **, &)
        super(broadcasting, callback, **, &)
        cabby_state.write_raw(WHISPER_STREAM, broadcasting) if whisper
      end

      def stream_for(broadcastable, callback = nil, whisper: false, **, &)
        stream_from(broadcasting_for(broadcastable), callback, whisper:, **, &)
      end

      def stop_stream_from(broadcasting)
        super
        cabby_stop_whispers if String(broadcasting) == cabby_state.read_raw(WHISPER_STREAM)
      end

      def stop_all_streams
        super
        cabby_stop_whispers
      end

      private

      def cabby_stop_whispers = cabby_state.write_raw(WHISPER_STREAM, "")
    end
  end
end
