module Cabby
  module Rails
    # Presence and whispers on a channel's streams. The server keeps both streams in the
    # channel's state between calls, under keys of its own; outside a Cabby call (Action
    # Cable's own server, channel tests) the streams start as usual and nothing else happens.
    module Channel
      WHISPER_STREAM = "$w".freeze
      PRESENCE_STREAM = "$p".freeze

      # The presence event for the answer to this call: the last join or leave, if any.
      attr_reader :cabby_presence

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

      # Joins the presence set of `stream` (by default the first stream started in this call),
      # which also carries the join and leave events. A member is its id: sessions with the
      # same id count once.
      def join_presence(stream = nil, id: user_presence_id, info: user_presence_info)
        started = RPC::Compat.streams(self)
        stream = String(stream || started.first ||
                        raise(ArgumentError, "join_presence needs a stream: start one first or pass its name"))
        stream_from(stream) unless started.include?(stream)
        cabby_state.write_raw(PRESENCE_STREAM, stream)
        cabby_presence_event("join", id, info: ActiveSupport::JSON.encode(info))
      end

      def leave_presence(id = user_presence_id)
        cabby_presence_event("leave", id)
      end

      private

      # The app defines these to join and leave with no arguments.
      def user_presence_id = nil

      def user_presence_info = nil

      # Prefixed, as the app's channels share the namespace: an action may well be `presence`.
      def cabby_presence_event(type, id, **fields)
        raise ArgumentError, "presence needs an id: define user_presence_id or pass one" if id.to_s.empty?

        @cabby_presence = { type: type, id: id.to_s, **fields }
      end

      def cabby_stop_whispers = cabby_state.write_raw(WHISPER_STREAM, "")
    end
  end
end
