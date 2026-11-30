module Cabby
  module Rails
    class Railtie < ::Rails::Railtie
      # Before the app's initializers, so a Cabby.configure block there sits over the file.
      initializer "cabby.config_file", before: :load_config_initializers do |app|
        Cabby.config.load_file(app.root.join("config/cabby.yml").to_s, ::Rails.env)
      end

      initializer "cabby.state_attr_accessor" do
        ActiveSupport.on_load(:action_cable_connection) { include Cabby::Rails::State }
        ActiveSupport.on_load(:action_cable_channel) { include Cabby::Rails::State }
      end

      initializer "cabby.channel" do
        ActiveSupport.on_load(:action_cable_channel) { include Cabby::Rails::Channel }
      end

      initializer "cabby.helper" do
        ActiveSupport.on_load(:action_view) { include Cabby::Rails::Helper }
      end

      # Only with turbo-rails. Turbo's helpers reach views through each controller's helper module
      # (`helper Turbo::Engine.helpers`), which comes before Action View's own, so the option goes
      # on Turbo's module itself: every view, mailer, renderer and helper test that has
      # turbo_stream_from gets it, whatever included the module before. After initialization,
      # when Turbo's helpers can be loaded; Turbo loads them once and never reloads them, so one
      # prepend lasts.
      config.after_initialize do
        ::Turbo::StreamsHelper.prepend(Cabby::Rails::TurboStreamSince) if defined?(::Turbo::Engine)
      end

      # Whatever the adapter, so the options work in every environment (the test adapter too).
      initializer "cabby.broadcast_options" do
        ActiveSupport.on_load(:action_cable) { ::ActionCable::Server::Base.prepend(BroadcastOptions::Server) }
        ActiveSupport.on_load(:action_cable_channel) do
          prepend BroadcastOptions::Channel
          singleton_class.prepend BroadcastOptions::Channel
        end
      end

      initializer "cabby.socket_id" do |app|
        app.middleware.use Cabby::Rails::SocketId
      end

      # Registered when the gem loads, so it runs before Turbo's own after_initialize, which
      # reads config.turbo.signed_stream_verifier_key; the app's initializers have run by then.
      config.after_initialize do |app|
        Cabby::Rails::RPC.check_configuration(::Rails.logger)
        Cabby::Rails::Wiring.turbo_verifier_key(app.config.turbo, Cabby.config) if app.config.respond_to?(:turbo)

        server = ::ActionCable.server
        if Cabby::Rails::Wiring.cabby_adapter?(server.config)
          Cabby::Rails::Wiring.action_cable_url(server.config, Cabby.config)
          # Remote disconnects do not go through the adapter's broadcast, so they are wired
          # before the adapter is first used.
          Cabby::Rails::RemoteConnections.install(server)
        end
      end
    end
  end
end
