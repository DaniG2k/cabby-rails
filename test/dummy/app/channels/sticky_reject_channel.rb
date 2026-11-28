# Keeps its streams when it unsubscribes, then refuses the subscription.
class StickyRejectChannel < ApplicationCable::Channel
  skip_callback :unsubscribe, :after, :stop_all_streams
  state_attr_accessor :room

  def subscribed
    self.room = "sticky"
    stream_from "sticky"
    reject
  end
end
