# Starts a stream, then refuses the subscription.
class LateRejectChannel < ApplicationCable::Channel
  def subscribed
    stream_from "secret_#{params[:room]}"
    transmit({ note: "before reject" })
    reject
  end

  def unsubscribed
    Events.record(:unsubscribed, channel: "late_reject")
  end
end
