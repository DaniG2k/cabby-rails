module Cabby
  class Error < StandardError; end

  # A setting is missing, unknown or invalid, or a broadcaster's client library is not there.
  class ConfigurationError < Error; end

  # Channel code that does not work when each command is one RPC call on a new channel
  # instance, raised where it runs once `require "cabby/rails/compatibility"` is loaded.
  class CompatibilityError < Error; end

  # The server did not take a broadcast. `status` is the HTTP status when there was one.
  class BroadcastError < Error
    attr_reader :status

    def initialize(message, status: nil)
      super(message)
      @status = status
    end
  end
end
