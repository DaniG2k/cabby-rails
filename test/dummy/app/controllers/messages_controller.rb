# A request that broadcasts to a room: everyone there but the browser that sent it.
class MessagesController < ActionController::API
  def create
    ActionCable.server.broadcast("chat_#{params[:room]}", { text: params[:text] }, to_others: true)
    render json: { sid: Cabby::Rails.current_sid }
  end
end
