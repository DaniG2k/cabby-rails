require "test_helper"
require "support/cop_helpers"

class StreamCallbacksCopTest < Minitest::Test
  include CopHelpers

  COP = RuboCop::Cop::Cabby::StreamCallbacks

  def test_a_block
    assert_offense(<<~RUBY)
      class ChatChannel < ApplicationCable::Channel
        def subscribed
          stream_from("chat") { |message| transmit(message) }
          ^^^^^^^^^^^^^^^^^^^ Cabby/StreamCallbacks: A stream callback does not run: Cabby sends each broadcast to the clients as it is. Shape the data before broadcasting.
          stream_for room do |message|
          ^^^^^^^^^^^^^^^ Cabby/StreamCallbacks: A stream callback does not run: Cabby sends each broadcast to the clients as it is. Shape the data before broadcasting.
            transmit(message)
          end
        end
      end
    RUBY
  end

  def test_a_callback_argument_or_a_block_argument
    assert_offense(<<~RUBY)
      class ChatChannel < ApplicationCable::Channel
        def subscribed
          stream_from "chat", ->(message) { transmit(message) }
                              ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Cabby/StreamCallbacks: A stream callback does not run: Cabby sends each broadcast to the clients as it is. Shape the data before broadcasting.
          stream_for room, method(:relay)
                           ^^^^^^^^^^^^^^ Cabby/StreamCallbacks: A stream callback does not run: Cabby sends each broadcast to the clients as it is. Shape the data before broadcasting.
          stream_from "news", &relay
                              ^^^^^^ Cabby/StreamCallbacks: A stream callback does not run: Cabby sends each broadcast to the clients as it is. Shape the data before broadcasting.
        end
      end
    RUBY
  end

  def test_a_coder_other_than_the_default
    assert_offense(<<~RUBY)
      class ChatChannel < ApplicationCable::Channel
        def subscribed
          stream_from "chat", coder: MessagePackCoder
                              ^^^^^^^^^^^^^^^^^^^^^^^ Cabby/StreamCallbacks: A coder other than `ActiveSupport::JSON` is not applied: Cabby sends each broadcast to the clients as it is.
          stream_for room, coder: ::JSON
                           ^^^^^^^^^^^^^ Cabby/StreamCallbacks: A coder other than `ActiveSupport::JSON` is not applied: Cabby sends each broadcast to the clients as it is.
        end
      end
    RUBY
  end

  def test_a_block_and_a_coder
    assert_offense(<<~RUBY)
      class ChatChannel < ApplicationCable::Channel
        def subscribed
          stream_from("chat", coder: Custom) { |message| transmit(message) }
                              ^^^^^^^^^^^^^ Cabby/StreamCallbacks: A coder other than `ActiveSupport::JSON` is not applied: Cabby sends each broadcast to the clients as it is.
          ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Cabby/StreamCallbacks: A stream callback does not run: Cabby sends each broadcast to the clients as it is. Shape the data before broadcasting.
        end
      end
    RUBY
  end

  def test_streams_that_work
    assert_no_offenses(<<~RUBY)
      class ChatChannel < ApplicationCable::Channel
        def subscribed
          stream_from "chat"
          stream_from "chat", coder: ActiveSupport::JSON
          stream_from "chat", coder: ::ActiveSupport::JSON
          stream_from "chat", coder: nil
          stream_from "chat", nil
          stream_for room
          stream_or_reject_for room
          stream_from "chat", coder: coder # not known here
          stream_from "chat", whisper: true
          stream_for room, whisper: true, coder: ActiveSupport::JSON
          [1, 2].each { |n| stream_from "chat_\#{n}" }
        end
      end
    RUBY
  end

  def test_outside_a_channel_or_sent_to_another_object
    assert_no_offenses(<<~RUBY)
      class EventStore < Store
        def subscribed
          stream_from("orders") { |event| handle(event) }
        end
      end

      class ChatChannel < ApplicationCable::Channel
        def subscribed
          events.stream_from("orders") { |event| handle(event) }
        end
      end
    RUBY
  end
end
