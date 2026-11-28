class RejectingChannel < ApplicationCable::Channel
  def subscribed
    reject
  end
end
