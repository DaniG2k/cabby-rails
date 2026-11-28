class RaisingChannel < ApplicationCable::Channel
  def subscribed
    stream_from "raising"
    raise "subscribe failed"
  end
end
