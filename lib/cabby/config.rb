module Cabby
  # Settings come from CABBY_* variables, then from assignments in code (Cabby.configure).
  # Each source is a lookup by setting name, so a configuration file can join as one more source.
  class Config
    ENV_NAMES = {
      secret: "CABBY_SECRET",
      http_rpc_secret: "CABBY_HTTP_RPC_SECRET"
    }.freeze

    # The server caps an RPC answer at 16 MiB by default; requests get the same bound.
    DEFAULT_RPC_MAX_BODY_SIZE = 16 * 1024 * 1024

    # The value the server reads as "turned off".
    NONE = "none".freeze

    attr_accessor :rpc_max_body_size

    def initialize(env = ENV)
      @env = env
      @assigned = {}
      @rpc_max_body_size = DEFAULT_RPC_MAX_BODY_SIZE
    end

    ENV_NAMES.each_key do |name|
      define_method(name) { setting(name) }
      define_method(:"#{name}=") { |value| @assigned[name] = value }
    end

    # The bearer Cabby sends on RPC calls: the explicit RPC secret, or the one derived from the
    # application secret, as the server does. An explicit "none" turns it off on both sides.
    def rpc_bearer
      return http_rpc_secret if http_rpc_secret
      return if raw(:http_rpc_secret).to_s.strip == NONE

      Secrets.rpc_bearer(secret) if secret
    end

    private

    def setting(name) = normalize(raw(name))

    def raw(name) = @assigned.fetch(name) { @env[ENV_NAMES.fetch(name)] }

    def normalize(value)
      value = value.to_s.strip
      value unless value.empty? || value == NONE
    end
  end
end
