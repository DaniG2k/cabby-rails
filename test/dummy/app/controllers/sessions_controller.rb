# Sets the cookies a connection authenticates with, the way a real login would.
class SessionsController < ActionController::Base
  def create
    session[:user_id] = params[:session_user_id] if params[:session_user_id]
    cookies.signed[:user_id] = params[:user_id] if params[:user_id]
    cookies.encrypted[:token] = params[:token] if params[:token]
    head :ok
  end
end
