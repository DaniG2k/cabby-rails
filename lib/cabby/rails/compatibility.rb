require "cabby/rails/compatibility/rules"
require "cabby/rails/compatibility/instance_variables"

module Cabby
  module Rails
    # Opt-in runtime checks: `require "cabby/rails/compatibility"` (in the development and test
    # environments) makes channel code that does not work when each command is one RPC call on a
    # new instance raise Cabby::CompatibilityError where it runs, on Cabby and in Action Cable's
    # channel tests alike. Code that works is left alone.
    module Compatibility
      def self.error(channel, message) = CompatibilityError.new("#{channel.class.name}: #{message}")

      module Streams
        # Other keywords go on unchanged to the stream_from below.
        def stream_from(broadcasting, callback = nil, coder: nil, **, &)
          raise Compatibility.error(self, STREAM_CALLBACK) if callback || block_given?
          raise Compatibility.error(self, STREAM_CODER) unless coder.nil? || coder == ActiveSupport::JSON

          super
        end
      end

      # The three calls Cabby makes on a channel.
      module Calls
        def subscribe_to_channel
          raise Compatibility.error(self, PERIODIC_TIMERS) if RPC::Compat.periodic_timers?(self.class)

          InstanceVariables.check(self, FIRST_CALL) { super }
        end

        def perform_action(data) = InstanceVariables.check(self, :action) { super }

        def unsubscribe_from_channel = InstanceVariables.check(self, LAST_CALL) { super }
      end
    end
  end
end

ActiveSupport.on_load(:action_cable_channel) do
  prepend Cabby::Rails::Compatibility::Calls, Cabby::Rails::Compatibility::Streams
end

# Action Cable's channel tests replace stream_from on the channel they test, with a module
# included into a channel that already has Streams; a copy, as Ruby adds a module only once.
ActiveSupport.on_load(:action_cable_channel_test_case) do
  ActionCable::Channel::ChannelStub.prepend(Cabby::Rails::Compatibility::Streams.dup)
end
