module RuboCop
  module Cop
    module Cabby
      # Checks for instance variables a channel sets in one call and reads in a later one: each
      # command is one RPC call on a new channel instance, so the value is gone. A value set and
      # read in the same call works (memoizing with `||=` included) and is not flagged.
      #
      # @example
      #   # bad
      #   class ChatChannel < ApplicationCable::Channel
      #     def subscribed
      #       @room = Room.find(params[:id])
      #       stream_for @room
      #     end
      #
      #     def speak(data) = @room.messages.create!(text: data["text"])
      #   end
      #
      #   # good
      #   class ChatChannel < ApplicationCable::Channel
      #     state_attr_accessor :room
      #
      #     def subscribed
      #       self.room = Room.find(params[:id])
      #       stream_for room
      #     end
      #
      #     def speak(data) = room.messages.create!(text: data["text"])
      #   end
      class InstanceVariables < Base
        include ChannelClass

        MSG = "`%<name>s` is set here and read in `%<call>s`, a later call, where it is nil: " \
              "#{::Cabby::Rails::Compatibility::STATE_HINT}".freeze

        def on_class(node)
          return unless channel_class?(node)

          ChannelCalls.new(node).each_lost_value do |location, name, call|
            add_offense(location, message: format(MSG, name: name, call: call))
          end
        end
      end
    end
  end
end
