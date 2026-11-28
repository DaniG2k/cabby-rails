class UserChannel < ApplicationCable::Channel
  def subscribed
    stream_for current_user
  end

  def unsubscribed
    Events.record(:unsubscribed, channel: "user", user: current_user&.id)
  end

  def stop
    stop_stream_for current_user
  end
end
