class ChatChannel < ApplicationCable::Channel
  state_attr_accessor :room, :member, :settings

  def subscribed
    self.room = params[:room]
    stream_from "chat_#{room}"
    transmit({ greeting: "hello #{current_user&.name}" }) if params[:greet]
  end

  def unsubscribed
    Events.record(:unsubscribed, channel: "chat", room: room, user: current_user&.id,
                                 member: member&.id, settings: settings)
  end

  def speak(data)
    transmit({ text: data["text"], room: room, user: current_user&.name })
  end

  def follow(data)
    stream_from "chat_#{data["room"]}"
  end

  def leave(data)
    stop_stream_from "chat_#{data["room"]}"
  end

  def leave_all
    stop_all_streams
  end

  # The channel defines no user_presence_id.
  def join_room
    join_presence("chat_#{room}")
  end

  def remember(data)
    self.room = data["room"] if data.key?("room")
    self.member = User.find(data["member"]) if data["member"]
    self.settings = data["settings"] if data.key?("settings")
    connection.locale = data["locale"] if data["locale"]
  end

  def recall
    transmit({ room: room, member: member&.name, settings: settings, locale: connection.locale })
  end

  def state_classes
    transmit({ room: room.class.name, locale: connection.locale.class.name })
  end

  def identity
    transmit({ tenant: connection.tenant, tenant_class: connection.tenant.class.name })
  end

  def whoami
    transmit({ sid: Cabby::Rails.current_sid })
  end

  # Everyone in the room but the sender.
  def shout(data)
    Cabby.broadcast("chat_#{room}", { text: data["text"] }, exclude_socket: Cabby::Rails.current_sid)
  end

  def touch_settings
    settings["seen"] = true
  end

  def kick
    connection.close(reason: "kicked", reconnect: false)
  end

  def handled_boom
    stream_from "chat_handled"
    self.room = "handled"
    transmit({ before: true })
    raise HandledError, "handled in an action"
  end

  def boom
    raise ArgumentError, "boom in an action"
  end
end
