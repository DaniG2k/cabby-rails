module Cabby
  class Error < StandardError; end

  # A setting is missing, unknown or invalid, or a broadcaster's client library is not there.
  class ConfigurationError < Error; end

  # The server did not take a broadcast. `status` is the HTTP status when there was one.
  class BroadcastError < Error
    attr_reader :status

    def initialize(message, status: nil)
      super(message)
      @status = status
    end
  end
end
