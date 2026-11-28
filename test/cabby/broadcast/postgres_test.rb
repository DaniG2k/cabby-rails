require "test_helper"
require "support/postgres_db"

# Inserts into the server's broadcasts table, inside the app's own transaction.
class PostgresBroadcastTest < Minitest::Test
  JSON_BODY = '{"stream":"chat","data":"hi"}'.freeze

  def setup
    skip PostgresDb.skip_message unless PostgresDb.available?
    require "active_record"
    ActiveRecord::Base.establish_connection(PostgresDb.active_record_config)
    @schema = PostgresDb.schema
    # The table as the server creates it (postgres/schema.rs, version 1).
    execute(<<~SQL)
      CREATE TABLE IF NOT EXISTS "#{@schema}"."cabby_broadcasts" (
        id BIGSERIAL PRIMARY KEY, payload TEXT NOT NULL, created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      )
    SQL
    execute(%(TRUNCATE "#{@schema}"."cabby_broadcasts"))
    require "cabby/broadcast/postgres"
    @broadcaster = Cabby::Broadcast::Postgres.new(schema: @schema, table_prefix: "cabby_")
  end

  def test_inserts_the_payload
    @broadcaster.broadcast(JSON_BODY)

    assert_equal [JSON_BODY], payloads
  end

  def test_a_committed_transaction_delivers
    ActiveRecord::Base.transaction { @broadcaster.broadcast(JSON_BODY) }

    assert_equal [JSON_BODY], payloads
  end

  def test_a_rolled_back_transaction_delivers_nothing
    ActiveRecord::Base.transaction do
      @broadcaster.broadcast(JSON_BODY)
      raise ActiveRecord::Rollback
    end

    assert_empty payloads
  end

  def test_from_config
    config = Cabby::Config.new("CABBY_POSTGRES_SCHEMA" => @schema, "CABBY_POSTGRES_TABLE_PREFIX" => "")
    execute(%(CREATE TABLE IF NOT EXISTS "#{@schema}"."broadcasts" (id BIGSERIAL PRIMARY KEY, payload TEXT NOT NULL)))

    Cabby::Broadcast::Postgres.from_config(config).broadcast(JSON_BODY)

    assert_equal [JSON_BODY],
                 ActiveRecord::Base.connection.select_values(%(SELECT payload FROM "#{@schema}"."broadcasts"))
  end

  def test_names_are_checked_as_the_server_checks_them
    ["bad-name", "", "1st", 'x"; DROP TABLE y; --', "a" * 64].each do |schema|
      assert_raises(Cabby::ConfigurationError, schema) { Cabby::Broadcast::Postgres.new(schema: schema, table_prefix: "") }
    end
    assert_raises(Cabby::ConfigurationError) { Cabby::Broadcast::Postgres.new(schema: "public", table_prefix: "x-") }
    assert_raises(Cabby::ConfigurationError) { Cabby::Broadcast::Postgres.new(schema: "public", table_prefix: "a" * 38) }
  end

  def test_a_missing_table_is_a_broadcast_error
    broadcaster = Cabby::Broadcast::Postgres.new(schema: @schema, table_prefix: "missing_")

    error = assert_raises(Cabby::BroadcastError) { broadcaster.broadcast(JSON_BODY) }
    assert_match(/missing_broadcasts/, error.message)
  end

  private

  def execute(sql) = ActiveRecord::Base.connection.execute(sql)

  def payloads
    ActiveRecord::Base.connection.select_values(%(SELECT payload FROM "#{@schema}"."cabby_broadcasts" ORDER BY id))
  end
end
