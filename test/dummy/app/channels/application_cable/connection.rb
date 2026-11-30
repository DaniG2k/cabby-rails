module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user, :tenant, :visit
    state_attr_accessor :token, :locale
    attr_reader :greeting

    before_command { Events.record(:before_command, user: current_user&.id) }

    rescue_from HandledError do |error|
      transmit({ type: "handled", message: error.message })
    end

    def connect
      Events.record(:connect, executor: Rails.application.executor.active?,
                              url: request.url, ip: request.remote_ip)
      reject_unauthorized_connection if request.params[:reject]
      raise "connect failed" if request.params[:raise]

      self.current_user = find_user
      self.tenant = request.headers["X-Tenant"]
      self.visit = request.params[:visit]&.to_i
      self.token = cookies.encrypted[:token]
      self.locale = request.params[:locale] if request.params[:locale]
      @greeting = "hello"
      logger.info "connected with tags"
      reject_unauthorized_connection unless current_user || request.params[:anonymous]
    end

    def disconnect
      Events.record(:disconnect, user: current_user&.id, tenant: tenant, locale: locale)
    end

    private

    def find_user
      User.find_by_id(cookies.signed[:user_id] || request.session[:user_id])
    end
  end
end
