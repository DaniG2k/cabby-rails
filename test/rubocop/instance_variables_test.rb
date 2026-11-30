require "test_helper"
require "support/cop_helpers"

class InstanceVariablesCopTest < Minitest::Test
  include CopHelpers

  COP = RuboCop::Cop::Cabby::InstanceVariables

  def test_set_in_subscribed_and_read_in_an_action
    assert_offense(<<~RUBY)
      class ChatChannel < ApplicationCable::Channel
        def subscribed
          @room = Room.find(params[:id])
          ^^^^^ Cabby/InstanceVariables: `@room` is set here and read in `speak`, a later call, where it is nil: a channel instance lasts one RPC call. Use `state_attr_accessor`.
          stream_for @room
        end

        def speak(data)
          @room.messages.create!(text: data["text"])
        end
      end
    RUBY
  end

  def test_set_in_one_action_and_read_in_another
    assert_offense(<<~RUBY)
      class ChatChannel < ApplicationCable::Channel
        def join(data)
          @nickname = data["nickname"]
          ^^^^^^^^^ Cabby/InstanceVariables: `@nickname` is set here and read in `speak`, a later call, where it is nil: a channel instance lasts one RPC call. Use `state_attr_accessor`.
        end

        def speak(data)
          transmit({ from: @nickname, text: data["text"] })
        end
      end
    RUBY
  end

  def test_set_through_a_subscribe_callback_and_read_in_unsubscribed
    assert_offense(<<~RUBY)
      class ChatChannel < ApplicationCable::Channel
        before_subscribe :load_room
        after_subscribe { @joined_at = Time.current }
                          ^^^^^^^^^^ Cabby/InstanceVariables: `@joined_at` is set here and read in `unsubscribed`, a later call, where it is nil: a channel instance lasts one RPC call. Use `state_attr_accessor`.

        def subscribed
          stream_for @room
        end

        def unsubscribed
          @room.leave(current_user, after: @joined_at)
        end

        private

        def load_room
          @room = Room.find(params[:id])
          ^^^^^ Cabby/InstanceVariables: `@room` is set here and read in `unsubscribed`, a later call, where it is nil: a channel instance lasts one RPC call. Use `state_attr_accessor`.
        end
      end
    RUBY
  end

  def test_read_through_a_helper_or_an_attribute_reader
    assert_offense(<<~RUBY)
      class ChatChannel < ApplicationCable::Channel
        def subscribed
          @room = Room.find(params[:id])
          ^^^^^ Cabby/InstanceVariables: `@room` is set here and read in `speak`, a later call, where it is nil: a channel instance lasts one RPC call. Use `state_attr_accessor`.
          self.member = current_user
          ^^^^^^^^^^^^^^^^^^^^^^^^^^ Cabby/InstanceVariables: `@member` is set here and read in `speak`, a later call, where it is nil: a channel instance lasts one RPC call. Use `state_attr_accessor`.
        end

        def speak(data)
          post(data["text"], by: member)
        end

        private

        attr_accessor :member

        def post(text, by:)
          @room.messages.create!(text: text, user: by)
        end
      end
    RUBY
  end

  def test_a_value_kept_from_a_reset
    assert_offense(<<~RUBY)
      class CounterChannel < ApplicationCable::Channel
        def subscribed
          @count = 0
          ^^^^^^ Cabby/InstanceVariables: `@count` is set here and read in `bump`, a later call, where it is nil: a channel instance lasts one RPC call. Use `state_attr_accessor`.
        end

        def bump
          @count += 1
        end
      end
    RUBY
  end

  def test_checked_with_defined_in_a_later_call
    assert_offense(<<~RUBY)
      class ChatChannel < ApplicationCable::Channel
        def subscribed
          @joined = true
          ^^^^^^^ Cabby/InstanceVariables: `@joined` is set here and read in `leave`, a later call, where it is nil: a channel instance lasts one RPC call. Use `state_attr_accessor`.
        end

        def leave
          transmit({ left: true }) if defined?(@joined)
        end
      end
    RUBY
  end

  def test_private_methods_are_not_calls_of_their_own
    assert_no_offenses(<<~RUBY)
      class ChatChannel < ApplicationCable::Channel
        def subscribed
          @room = Room.find(params[:id])
          touch_room
          log_room
        end

        def log_room = logger.info(@room.name)
        private :log_room

        private def touch_room = @room.touch
      end
    RUBY
  end

  def test_set_in_an_action_and_read_in_unsubscribed
    assert_offense(<<~RUBY)
      class ChatChannel < ApplicationCable::Channel
        def join(data)
          @nickname = data["nickname"]
          ^^^^^^^^^ Cabby/InstanceVariables: `@nickname` is set here and read in `unsubscribed`, a later call, where it is nil: a channel instance lasts one RPC call. Use `state_attr_accessor`.
        end

        def unsubscribed
          broadcast_to(room, left: @nickname)
        end
      end
    RUBY
  end

  def test_nothing_runs_before_subscribe
    assert_no_offenses(<<~RUBY)
      class PresenceChannel < ApplicationCable::Channel
        before_subscribe { transmit({ seen: @last_seen }) }

        def subscribed
          transmit({ last_seen: @last_seen })
        end

        def seen
          @last_seen = Time.current
        end
      end
    RUBY
  end

  def test_nothing_runs_after_unsubscribe
    assert_no_offenses(<<~RUBY)
      class ChatChannel < ApplicationCable::Channel
        after_unsubscribe { @gone = true }

        def speak(data)
          transmit({ text: data["text"] }) unless @closed || @gone
        end

        def unsubscribed
          @closed = true
          close_room
        end

        private

        def close_room = @room_closed = true
      end
    RUBY
  end

  def test_a_helper_unsubscribe_shares_with_an_action
    assert_offense(<<~RUBY)
      class ChatChannel < ApplicationCable::Channel
        def close = close_room

        def unsubscribed = close_room

        def speak
          transmit({ closed: @room_closed })
        end

        private

        def close_room = @room_closed = true
                         ^^^^^^^^^^^^ Cabby/InstanceVariables: `@room_closed` is set here and read in `speak`, a later call, where it is nil: a channel instance lasts one RPC call. Use `state_attr_accessor`.
      end
    RUBY
  end

  def test_set_and_read_in_one_call
    assert_no_offenses(<<~RUBY)
      class ChatChannel < ApplicationCable::Channel
        before_subscribe :load_room
        after_subscribe { transmit({ room: @room.name }) }

        def subscribed
          stream_for @room
          announce
        end

        def speak(data)
          @text = data["text"].strip
          @room = Room.find(params[:id])
          @room.messages.create!(text: @text)
        end

        private

        def load_room
          @room = Room.find(params[:id])
        end

        def announce = transmit({ joined: @room.name })
      end
    RUBY
  end

  def test_memoized_in_each_call
    assert_no_offenses(<<~RUBY)
      class ChatChannel < ApplicationCable::Channel
        def subscribed
          stream_for room
        end

        def speak(data)
          room.messages.create!(text: data["text"], user: member)
        end

        private

        def room
          @room ||= Room.find(params[:id])
        end

        def member
          return @member if defined?(@member)

          @member = current_user
        end
      end
    RUBY
  end

  def test_set_in_initialize
    assert_no_offenses(<<~RUBY)
      class ChatChannel < ApplicationCable::Channel
        def initialize(*)
          super
          @started = Time.current
        end

        def speak = transmit({ since: @started })
      end
    RUBY
  end

  def test_values_the_class_never_sets
    assert_no_offenses(<<~RUBY)
      class ChatChannel < ApplicationCable::Channel
        include Roomy # sets @room in a callback of its own

        def speak(data)
          @room.messages.create!(text: data["text"])
        end
      end
    RUBY
  end

  def test_methods_no_call_runs
    assert_no_offenses(<<~RUBY)
      class ChatChannel < ApplicationCable::Channel
        rescue_from ActiveRecord::RecordNotFound, with: :missing

        def subscribed
          @room = Room.find(params[:id])
          stream_for @room
        end

        private

        def missing(error)
          transmit({ error: error.message, room: @room })
        end
      end
    RUBY
  end

  def test_class_level_values_and_nested_classes
    assert_no_offenses(<<~RUBY)
      class ChatChannel < ApplicationCable::Channel
        @rooms = {}

        class << self
          attr_reader :rooms
        end

        def self.cache = @cache ||= {}

        class Presence < ApplicationCable::Channel::Helper
          def a = @seen = true
          def b = @seen
        end

        def subscribed
          stream_from "chat"
        end
      end
    RUBY
  end

  def test_not_a_channel
    assert_no_offenses(<<~RUBY)
      class RoomsController < ApplicationController
        def show
          @room = Room.find(params[:id])
        end

        def update
          @room.update!(room_params)
        end
      end
    RUBY
  end
end
