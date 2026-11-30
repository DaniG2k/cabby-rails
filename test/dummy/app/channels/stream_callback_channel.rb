# Streams whose broadcasts would go through app code: a block, a callback, a coder.
class StreamCallbackChannel < ApplicationCable::Channel
  # Decodes a broadcast and shouts its text.
  module ShoutingCoder
    def self.decode(json) = ActiveSupport::JSON.decode(json).merge("text" => "shouted")
  end

  def subscribed
    case params[:kind]
    when "block" then stream_from("callback_block") { |message| handle(message) }
    when "callback" then stream_from("callback_lambda", ->(message) { handle(message) })
    when "stream_for" then stream_for(current_user) { |message| handle(message) }
    when "json_coder" then stream_from "callback_json_coder", coder: ActiveSupport::JSON
    when "custom_coder" then stream_from "callback_custom_coder", coder: ShoutingCoder
    end
  end

  private

  def handle(message)
    Events.record(:stream_callback, message: message)
    transmit({ wrapped: message })
  end
end
