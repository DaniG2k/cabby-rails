module Cabby
  # Settings come from CABBY_* variables, then from assignments in code (Cabby.configure).
  # Each source is a lookup by setting name, so a configuration file can join as one more source.
  # Where the server reads the same variable, the gem reads it too and defaults to the
  # server's own default, so one environment configures both sides.
  class Config
    # The server's default stream, channel and subject name for broadcasts.
    SERVER_BROADCAST_NAME = "__anycable__".freeze

    # name => [environment variables in order, default, kind]
    SETTINGS = {
      secret: [%w[CABBY_SECRET], nil, :secret],
      http_rpc_secret: [%w[CABBY_HTTP_RPC_SECRET], nil, :secret],
      broadcast_key: [%w[CABBY_BROADCAST_KEY], nil, :secret],
      broadcast_adapter: [%w[CABBY_BROADCAST_ADAPTER], "http", :adapter],
      broadcast_url: [%w[CABBY_BROADCAST_URL], nil, :string],
      broadcast_open_timeout: [%w[CABBY_BROADCAST_OPEN_TIMEOUT], 2.0, :float],
      broadcast_read_timeout: [%w[CABBY_BROADCAST_READ_TIMEOUT], 5.0, :float],
      postgres_schema: [%w[CABBY_POSTGRES_SCHEMA], "public", :string],
      postgres_table_prefix: [%w[CABBY_POSTGRES_TABLE_PREFIX], "cabby_", :may_be_empty],
      redis_url: [%w[CABBY_REDIS_URL REDIS_URL], "redis://localhost:6379", :string],
      redisx_stream: [%w[CABBY_REDISX_STREAM], SERVER_BROADCAST_NAME, :string],
      redis_channel: [%w[CABBY_REDIS_CHANNEL], SERVER_BROADCAST_NAME, :string],
      nats_servers: [%w[CABBY_NATS_SERVERS], "nats://127.0.0.1:4222", :string],
      nats_channel: [%w[CABBY_NATS_CHANNEL], SERVER_BROADCAST_NAME, :string]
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

    SETTINGS.each_key do |name|
      define_method(name) { setting(name) }
      define_method(:"#{name}=") { |value| @assigned[name] = value }
    end

    # The bearer Cabby sends on RPC calls: the explicit RPC secret, or the one derived from the
    # application secret, as the server does. An explicit "none" turns it off on both sides.
    def rpc_bearer = bearer(:http_rpc_secret) { |secret| Secrets.rpc_bearer(secret) }

    # The bearer the server expects on broadcasts, derived the same way.
    def broadcast_bearer = bearer(:broadcast_key) { |secret| Secrets.broadcast_key(secret) }

    # The server serves broadcasts on its main port when they are authenticated, and on 8090
    # when they are not.
    def broadcast_url
      setting(:broadcast_url) ||
        (broadcast_bearer ? "http://localhost:8080/_broadcast" : "http://localhost:8090/_broadcast")
    end

    private

    def bearer(explicit)
      return setting(explicit) if setting(explicit)
      return if raw(explicit).to_s.strip == NONE

      yield secret if secret
    end

    def setting(name)
      _, default, kind = SETTINGS.fetch(name)
      value = raw(name)
      return default if value.nil?

      normalized = normalize(value, kind)
      normalized.nil? ? default : normalized
    end

    def raw(name)
      @assigned.fetch(name) do
        SETTINGS.fetch(name).first.lazy.map { |variable| @env[variable] }.find { |value| !value.nil? }
      end
    end

    def normalize(value, kind)
      case kind
      when :float then Float(value)
      when :may_be_empty then value.to_s.strip
      when :adapter then value.to_s.split(",").map { |a| a.strip.downcase }.reject(&:empty?).first
      else
        text = value.to_s.strip
        text unless text.empty? || (kind == :secret && text == NONE)
      end
    end
  end
end
