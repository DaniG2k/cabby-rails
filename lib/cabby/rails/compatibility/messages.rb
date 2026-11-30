module Cabby
  module Rails
    # What the opt-in checks report: the RuboCop cops (cabby/rails/rubocop) and the runtime
    # checks (cabby/rails/compatibility) say the same thing. Plain Ruby, so the cops load it
    # without Rails.
    module Compatibility
      ONE_CALL = "a channel instance lasts one RPC call".freeze
      STATE_HINT = "#{ONE_CALL}. Use `state_attr_accessor`.".freeze

      PERIODIC_TIMERS = "`periodically` timers do not run: #{ONE_CALL}. Use a job instead.".freeze
      STREAM_CALLBACK = "A stream callback does not run: Cabby sends each broadcast to the clients as it is. " \
                        "Shape the data before broadcasting.".freeze
      STREAM_CODER = "A coder other than `ActiveSupport::JSON` is not applied: Cabby sends each broadcast to " \
                     "the clients as it is.".freeze
    end
  end
end
