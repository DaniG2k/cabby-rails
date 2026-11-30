module Cabby
  module Rails
    # What the opt-in checks decide and report: the RuboCop cops (cabby/rails/rubocop) and the
    # runtime checks (cabby/rails/compatibility) follow the same rules and say the same thing.
    # Plain Ruby, so the cops load it without Rails.
    module Compatibility
      ONE_CALL = "a channel instance lasts one RPC call".freeze
      STATE_HINT = "#{ONE_CALL}. Use `state_attr_accessor`.".freeze

      PERIODIC_TIMERS = "`periodically` timers do not run: #{ONE_CALL}. Use a job instead.".freeze
      STREAM_CALLBACK = "A stream callback does not run: Cabby sends each broadcast to the clients as it is. " \
                        "Shape the data before broadcasting.".freeze
      STREAM_CODER = "A coder other than `ActiveSupport::JSON` is not applied: Cabby sends each broadcast to " \
                     "the clients as it is.".freeze

      # A subscription's calls, named after the channel method each runs: `subscribed` comes
      # first and `unsubscribed` last, with Cabby or without. A value set in one call is lost
      # to another only if the first can run before the second.
      FIRST_CALL = :subscribed
      LAST_CALL = :unsubscribed

      module_function

      # Whether a call can read what an earlier call set.
      def reads_earlier_calls?(call) = call != FIRST_CALL

      # Whether what a call sets can reach a later call.
      def sets_for_later_calls?(call) = call != LAST_CALL
    end
  end
end
