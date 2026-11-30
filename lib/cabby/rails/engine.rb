require "cabby/rails/browser_client"

module Cabby
  module Rails
    # Puts the browser client (app/assets/javascripts: @cabby/web and @cabby/web/turbo) on the
    # app's asset path: Propshaft and Sprockets both read an engine's app/assets directories. The
    # import map pins are added by bin/rails g cabby:setup and cabby:client.
    class Engine < ::Rails::Engine
      initializer "cabby.client_asset" do |app|
        # Sprockets serves only the files listed for precompilation; Propshaft serves them all.
        app.config.assets.precompile += BrowserClient::FILES.values if app.config.respond_to?(:assets)
      end
    end
  end
end
