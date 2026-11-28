require "openssl"

module Cabby
  # The server derives its RPC and broadcast bearers from the application secret when they are
  # not set explicitly; the app computes the same values so one secret configures both sides.
  module Secrets
    RPC_PHRASE = "rpc-cable".freeze
    BROADCAST_PHRASE = "broadcast-cable".freeze

    module_function

    def rpc_bearer(secret) = sign(secret, RPC_PHRASE)

    def broadcast_key(secret) = sign(secret, BROADCAST_PHRASE)

    def sign(secret, phrase) = OpenSSL::HMAC.hexdigest("SHA256", secret, phrase)
  end
end
