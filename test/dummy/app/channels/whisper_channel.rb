# Lets its subscribers whisper on the room's stream when the client asks for it.
class WhisperChannel < ApplicationCable::Channel
  def subscribed
    stream_from "typing_#{params[:room]}", whisper: params[:whisper]
  end

  def follow(data)
    stream_from data["stream"], whisper: true
  end

  def follow_user
    stream_for current_user, whisper: true
  end

  def stop(data)
    stop_stream_from data["stream"]
  end

  def stop_all
    stop_all_streams
  end
end
