module Cabby
  module Rails
    # `since` on turbo_stream_from, prepended to Turbo::StreamsHelper: the time, in whole unix
    # seconds, from which the browser client's <turbo-cable-stream-source> asks for the broadcasts
    # made to its stream, so a page gets those made between its render and its subscribe.
    #
    #   turbo_stream_from @room                     # the turbo_streams_since setting (off by default)
    #   turbo_stream_from @room, since: true        # the time of the render
    #   turbo_stream_from @room, since: false       # none, whatever the setting
    #   turbo_stream_from @room, since: @loaded_at  # a Time or unix seconds of the app's own
    #
    # Without `since` the tag is Turbo's own, attribute for attribute.
    module TurboStreamSince
      def turbo_stream_from(*streamables, since: Cabby.config.turbo_streams_since, **attributes)
        attributes[:since] = TurboStreamSince.seconds(since) if since
        super(*streamables, **attributes)
      end

      # Floored, never rounded up: a second too early repeats a few broadcasts, a second too late
      # loses them.
      def self.seconds(since)
        case since
        when true then Time.now.to_i
        when Numeric then since.floor
        when Time, DateTime, ActiveSupport::TimeWithZone then since.to_i
        else raise ArgumentError, "turbo_stream_from since: takes true, false, a Time or unix seconds, " \
                                  "not #{since.inspect}"
        end
      end
    end
  end
end
