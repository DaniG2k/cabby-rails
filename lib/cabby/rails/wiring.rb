module Cabby
  module Rails
    # What the Railtie hands Action Cable and Turbo so they point at the server; each leaves a
    # value the app set itself alone.
    module Wiring
      module_function

      def cabby_adapter?(server_config)
        cable = server_config.cable || {}
        (cable[:adapter] || cable["adapter"]).to_s == "cabby"
      end

      # `action_cable_meta_tag` (and Turbo, which reads it) then point browsers at the server.
      def action_cable_url(server_config, config)
        return unless cabby_adapter?(server_config) && server_config.url.nil? && config.url

        server_config.url = config.url
      end

      # The key the server's --turbo_streams verifies with, so it confirms Turbo subscriptions
      # itself. Set on Turbo's own config before Turbo reads it at boot.
      def turbo_verifier_key(turbo_config, config)
        return unless config.turbo_streams && turbo_config.signed_stream_verifier_key.nil?

        key = config.turbo_streams_key
        turbo_config.signed_stream_verifier_key = key if key
      end
    end
  end
end
