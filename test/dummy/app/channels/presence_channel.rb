# Joins the room's presence as the user, by record id.
class PresenceChannel < ApplicationCable::Channel
  def subscribed
    stream_from "presence_#{params[:room]}"
    join_presence
  end

  def leave
    leave_presence
  end

  def join_as(data)
    join_presence("presence_#{data["room"]}", id: data["id"], info: data["info"])
  end

  # No stream started in this call.
  def join_again
    join_presence
  end

  private

  def user_presence_id = current_user.id

  def user_presence_info = { name: current_user.name }
end
