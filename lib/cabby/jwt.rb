require "json"
require "openssl"

module Cabby
  # Tokens the server identifies a client with, without calling the app's connect: an HS256
  # JWT whose `ext` claim holds the identifiers string and `exp` its expiry, verified with
  # --jwt_secret, else --secret.
  module JWT
    HEADER = { alg: "HS256", typ: "JWT" }.freeze

    module_function

    def encode(claims, key)
      signing_input = [HEADER, claims].map { |part| base64url(JSON.generate(part)) }.join(".")
      "#{signing_input}.#{base64url(OpenSSL::HMAC.digest("SHA256", key, signing_input))}"
    end

    def base64url(bytes) = [bytes].pack("m0").tr("+/", "-_").delete("=")
  end

  class << self
    # A token for the client the identifiers name, as the app's connection declares them with
    # `identified_by`: `Cabby.jwt(current_user: user)`. The identifiers are encoded as connect
    # answers them, so channels see the same values either way. Valid for `ttl` seconds
    # (jwt_ttl by default).
    def jwt(ttl: config.jwt_ttl, **identifiers)
      ttl = Integer(ttl)
      raise ArgumentError, "ttl must be a positive number of seconds, not #{ttl}" unless ttl.positive?

      claims = { ext: Rails::Identifiers.encode_declared(identifiers), exp: Time.now.to_i + ttl }
      JWT.encode(claims, required_key(config.jwt_key, "generating tokens", :jwt_secret, :secret))
    end
  end
end
