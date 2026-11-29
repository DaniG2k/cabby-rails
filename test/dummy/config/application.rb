require "rails"
require "action_controller/railtie"
require "action_cable/engine"
require "propshaft"
require "importmap-rails"
require "turbo-rails"
require "cabby-rails"

module Dummy
  # Every log line of the dummy app, for tests that check what was logged.
  LOG = StringIO.new

  class Application < Rails::Application
    config.load_defaults Rails::VERSION::STRING.to_f
    config.root = File.expand_path("..", __dir__)
    config.eager_load = false
    config.enable_reloading = false
    config.secret_key_base = "dummy-secret-key-base-for-tests-only-0123456789abcdef"
    config.logger = ActiveSupport::TaggedLogging.new(ActiveSupport::Logger.new(LOG))
    config.log_level = :debug
    config.hosts.clear
    config.session_store :cookie_store, key: "_dummy_session"
    config.action_cable.disable_request_forgery_protection = true
  end
end
