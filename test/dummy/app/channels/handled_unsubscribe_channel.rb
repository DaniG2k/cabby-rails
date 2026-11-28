class HandledUnsubscribeChannel < ApplicationCable::Channel
  def unsubscribed
    raise HandledError, "handled in unsubscribed"
  end
end
