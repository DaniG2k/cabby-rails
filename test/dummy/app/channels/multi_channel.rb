class MultiChannel < ApplicationCable::Channel
  def subscribed
    stream_from "first"
    stream_from "second"
    stream_for current_user
  end
end
