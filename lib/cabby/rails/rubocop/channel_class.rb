module RuboCop
  module Cop
    module Cabby
      # A channel is a class whose superclass is ActionCable::Channel::Base or is named
      # `...Channel` (ApplicationCable::Channel, an app's own base channel). Recognized by its
      # superclass, not its file, so channels are found wherever they live, and the connection
      # and plain classes in app/channels are left alone.
      module ChannelClass
        BASE = "ActionCable::Channel::Base".freeze

        private

        def channel_class?(class_node)
          superclass = class_node&.parent_class
          return false unless superclass&.const_type?

          name = superclass.const_name
          name == BASE || name.end_with?("Channel")
        end

        # A method of the channel itself, called in its body or its methods (not in a class
        # nested in it).
        def channel_call?(node) = own_call?(node) && channel_class?(node.each_ancestor(:class).first)

        # Sent to the instance or class itself: no receiver, or `self`.
        def own_call?(node) = node.receiver.nil? || node.receiver.self_type?
      end
    end
  end
end
