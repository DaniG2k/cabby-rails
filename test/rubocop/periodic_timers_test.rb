require "test_helper"
require "support/cop_helpers"

class PeriodicTimersCopTest < Minitest::Test
  include CopHelpers

  COP = RuboCop::Cop::Cabby::PeriodicTimers

  def test_periodically_in_a_channel
    assert_offense(<<~RUBY)
      class TickerChannel < ApplicationCable::Channel
        periodically :tick, every: 1
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Cabby/PeriodicTimers: `periodically` timers do not run: a channel instance lasts one RPC call. Use a job instead.
      end
    RUBY
  end

  def test_periodically_with_a_block
    assert_offense(<<~RUBY)
      class TickerChannel < ApplicationCable::Channel
        periodically(every: 1) { transmit({}) }
        ^^^^^^^^^^^^^^^^^^^^^^ Cabby/PeriodicTimers: `periodically` timers do not run: a channel instance lasts one RPC call. Use a job instead.
      end
    RUBY
  end

  def test_a_channel_is_a_class_whose_superclass_is_named_channel
    assert_offense(<<~RUBY)
      module ApplicationCable
        class Channel < ActionCable::Channel::Base
          periodically :a, every: 1
          ^^^^^^^^^^^^^^^^^^^^^^^^^ Cabby/PeriodicTimers: `periodically` timers do not run: a channel instance lasts one RPC call. Use a job instead.
        end
      end

      class AdminChannel < ::ApplicationCable::Channel
        periodically :b, every: 1
        ^^^^^^^^^^^^^^^^^^^^^^^^^ Cabby/PeriodicTimers: `periodically` timers do not run: a channel instance lasts one RPC call. Use a job instead.
      end

      class Admin::AuditChannel < Admin::BaseChannel
        periodically :c, every: 1
        ^^^^^^^^^^^^^^^^^^^^^^^^^ Cabby/PeriodicTimers: `periodically` timers do not run: a channel instance lasts one RPC call. Use a job instead.
      end
    RUBY
  end

  def test_not_a_channel
    assert_no_offenses(<<~RUBY)
      class Report < ApplicationJob
        periodically :refresh, every: 1
      end

      class TvChannel < ApplicationRecord
        periodically :refresh, every: 1
      end

      class Channel
        periodically :refresh, every: 1
      end
    RUBY
  end

  def test_a_class_nested_in_a_channel_is_not_the_channel
    assert_no_offenses(<<~RUBY)
      class TickerChannel < ApplicationCable::Channel
        class Scheduler < Base
          periodically :refresh, every: 1
        end
      end
    RUBY
  end

  def test_periodically_sent_to_another_object
    assert_no_offenses(<<~RUBY)
      class TickerChannel < ApplicationCable::Channel
        def subscribed
          Scheduler.periodically(:refresh, every: 1)
        end
      end
    RUBY
  end
end
