module Cabby
  module Broadcast
    # Inserts into the server's outbox table on the app's own Active Record connection, so a
    # broadcast made inside a transaction reaches the server only if the transaction commits.
    class Postgres
      # The server's rule for the names it writes into SQL (postgres/mod.rs).
      IDENTIFIER = /\A[A-Za-z_][A-Za-z0-9_]*\z/
      MAX_IDENTIFIER = 63
      # Room the server keeps for its longest table suffix (`pubsub_overflow_expires_at`).
      MAX_PREFIX = MAX_IDENTIFIER - "pubsub_overflow_expires_at".size

      attr_reader :table

      def self.from_config(config)
        new(schema: config.postgres_schema, table_prefix: config.postgres_table_prefix)
      end

      def initialize(schema:, table_prefix:)
        Broadcast.require_library("active_record", "activerecord", "postgres") unless defined?(::ActiveRecord::Base)
        check_name("postgres_schema", schema, MAX_IDENTIFIER)
        check_name("postgres_table_prefix", table_prefix, MAX_PREFIX) unless table_prefix.empty?
        @table = %("#{schema}"."#{table_prefix}broadcasts")
        @sql = "INSERT INTO #{@table} (payload) VALUES ($1)"
      end

      def broadcast(json)
        ::ActiveRecord::Base.with_connection do |connection|
          unless connection.adapter_name.match?(/postg/i)
            raise ConfigurationError, "the postgres broadcaster needs a PostgreSQL connection, " \
                                      "not #{connection.adapter_name}"
          end

          connection.exec_query(@sql, "Cabby broadcast", [json])
        end
        nil
      rescue ::ActiveRecord::StatementInvalid => e
        raise BroadcastError, "Cabby broadcast into #{@table} failed: #{e.message.lines.first&.strip}"
      end

      def shutdown = nil

      private

      def check_name(setting, value, max)
        return if value.match?(IDENTIFIER) && value.bytesize <= max

        raise ConfigurationError, "invalid #{setting} #{value.inspect}: it must match " \
                                  "#{IDENTIFIER.source} and be at most #{max} bytes, as on the server"
      end
    end
  end
end
