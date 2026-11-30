# Instance variables, used within one call and across calls.
class InstanceVariableChannel < ApplicationCable::Channel
  before_subscribe { @prepared = true }

  def subscribed
    @room = params[:room]
    stream_from "ivar_#{@room}"
    transmit({ prepared: @prepared })
  end

  # Reads what `subscribed` set, in a later call.
  def recall
    transmit({ room: @room })
  end

  # Memoized within the call.
  def shout_room
    transmit({ room: shouted_room, again: shouted_room })
  end

  # Counts across calls.
  def count
    @count = (@count || 0) + 1
    transmit({ count: @count })
  end

  # Transmits after the call has answered.
  def later
    Thread.new do
      sleep 0.1
      transmit({ late: true })
    end
  end

  # A value the connection set in `connect`.
  def greeting
    transmit({ greeting: connection.greeting })
  end

  private

  def shouted_room = @shouted_room ||= params[:room].upcase
end
