module Cabby
  module Rails
    class Railtie < ::Rails::Railtie
      initializer "cabby.state_attr_accessor" do
        ActiveSupport.on_load(:action_cable_connection) { include Cabby::Rails::State }
        ActiveSupport.on_load(:action_cable_channel) { include Cabby::Rails::State }
      end

      config.after_initialize do
        Cabby::Rails::RPC.check_configuration(::Rails.logger)
        # Remote disconnects do not go through the adapter's broadcast, so they are wired
        # before the adapter is first used.
        cable = ::ActionCable.server.config.cable || {}
        if (cable[:adapter] || cable["adapter"]).to_s == "cabby"
          Cabby::Rails::RemoteConnections.install(::ActionCable.server)
        end
      end
    end
  end
end
