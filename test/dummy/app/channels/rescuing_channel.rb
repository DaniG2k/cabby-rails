class RescuingChannel < ApplicationCable::Channel
  rescue_from KeyError do |error|
    transmit({ rescued: error.message })
  end

  def fetch_missing
    {}.fetch(:missing)
  end
end
