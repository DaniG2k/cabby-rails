class HandledSubscribeChannel < ApplicationCable::Channel
  def subscribed
    stream_from "handled_subscribe"
    transmit({ before: true })
    raise HandledError, "handled in subscribed"
  end
end
