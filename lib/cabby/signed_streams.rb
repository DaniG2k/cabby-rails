require "json"
require "openssl"
require "active_support/security_utils"

module Cabby
  # Stream names signed so the server can let a client subscribe to them without asking the
  # app: Base64(JSON(name)) + "--" + hex(HMAC-SHA256(key, Base64 part)), the message format of
  # ActiveSupport::MessageVerifier with SHA256 and JSON, which the server verifies.
  module SignedStreams
    module_function

    def sign(name, key)
      data = [JSON.generate(name.to_s)].pack("m0")
      "#{data}--#{digest(data, key)}"
    end

    # The name, or nil when the signature does not match or the message is not a signed name.
    def verify(signed, key)
      data, digest, *rest = signed.to_s.split("--")
      return unless rest.empty? && data && digest
      return unless ActiveSupport::SecurityUtils.secure_compare(digest, digest(data, key))

      name = JSON.parse(data.unpack1("m0"))
      name if name.is_a?(String)
    rescue ArgumentError, JSON::ParserError
      nil
    end

    def digest(data, key) = OpenSSL::HMAC.hexdigest("SHA256", key, data)
  end

  class << self
    # A stream name the server accepts on its signed streams channel (`$pubsub`) without an
    # RPC call. Signed with streams_secret, or else the application secret, as the server
    # verifies.
    def sign_stream(name) = SignedStreams.sign(name, streams_key!)

    def verify_stream(signed) = SignedStreams.verify(signed, streams_key!)

    private

    def streams_key!
      config.streams_key or
        raise ConfigurationError, "signing stream names needs streams_secret or secret (CABBY_STREAMS_SECRET, " \
                                  "CABBY_SECRET)"
    end
  end
end
