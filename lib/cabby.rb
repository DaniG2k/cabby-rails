require "cabby/rails/version"
require "cabby/secrets"
require "cabby/config"

module Cabby
  class << self
    attr_writer :config

    def config
      @config ||= Config.new
    end

    def configure
      yield config
    end
  end
end
