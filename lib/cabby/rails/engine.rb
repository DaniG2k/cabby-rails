module Cabby
  module Rails
    # Puts the browser client (app/assets/javascripts/cabby-web.min.js, @cabby/web) on the app's
    # asset path: Propshaft and Sprockets both read an engine's app/assets directories. The
    # import map pin is added by bin/rails g cabby:setup.
    class Engine < ::Rails::Engine
      initializer "cabby.client_asset" do |app|
        # Sprockets serves only the files listed for precompilation; Propshaft serves them all.
        app.config.assets.precompile += %w[cabby-web.min.js] if app.config.respond_to?(:assets)
      end
    end
  end
end
