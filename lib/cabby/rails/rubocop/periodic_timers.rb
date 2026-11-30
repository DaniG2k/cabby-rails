module RuboCop
  module Cop
    module Cabby
      # Checks for `periodically` in channels: a channel instance lasts one RPC call, so its
      # timers never fire.
      #
      # @example
      #   # bad
      #   class TickerChannel < ApplicationCable::Channel
      #     periodically :tick, every: 5.seconds
      #   end
      #
      #   # good: a job broadcasts on a schedule
      #   class TickJob < ApplicationJob
      #     def perform = ActionCable.server.broadcast("ticker", { at: Time.current })
      #   end
      class PeriodicTimers < Base
        include ChannelClass

        MSG = ::Cabby::Rails::Compatibility::PERIODIC_TIMERS
        RESTRICT_ON_SEND = %i[periodically].freeze

        def on_send(node)
          add_offense(node) if own_call?(node) && in_channel?(node)
        end
      end
    end
  end
end
