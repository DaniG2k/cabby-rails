module Cabby
  module Rails
    class Railtie < ::Rails::Railtie
      initializer "cabby.state_attr_accessor" do
        ActiveSupport.on_load(:action_cable_connection) { include Cabby::Rails::State }
        ActiveSupport.on_load(:action_cable_channel) { include Cabby::Rails::State }
      end

      config.after_initialize { Cabby::Rails::RPC.check_configuration(::Rails.logger) }
    end
  end
end
