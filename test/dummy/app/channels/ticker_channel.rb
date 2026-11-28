class TickerChannel < ApplicationCable::Channel
  periodically :tick, every: 1

  def subscribed
    stream_from "ticker"
  end

  def tick
    Events.record(:tick)
  end
end
