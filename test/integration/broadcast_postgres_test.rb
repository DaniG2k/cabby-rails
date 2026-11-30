require "test_helper"
require "support/service_end_to_end"
require "support/postgres_db"

# The postgres broadcaster: a broadcast inside a transaction reaches clients only if it commits.
class BroadcastPostgresTest < ActiveSupport::TestCase
  include ServiceEndToEnd

  setup do
    skip PostgresDb.skip_message unless PostgresDb.available?
    require "active_record"
    ActiveRecord::Base.establish_connection(PostgresDb.active_record_config)
    schema = PostgresDb.schema
    start_cabby(["--broadcast_adapter=postgres", "--postgres_url=#{PostgresDb.url}", "--postgres_schema=#{schema}",
                 "--postgres_table_prefix=#{@name}_", "--postgres_channel=#{@name}"],
                "CABBY_BROADCAST_ADAPTER" => "postgres", "CABBY_POSTGRES_SCHEMA" => schema,
                "CABBY_POSTGRES_TABLE_PREFIX" => "#{@name}_")
    wait_until("the server's broadcasts table") do
      ActiveRecord::Base.connection.table_exists?(%(#{schema}.#{@name}_broadcasts))
    end
  end

  test "a broadcast in a committed transaction arrives; one in a rolled-back transaction does not" do
    client = subscribed_client(user_id: 1)

    ActiveRecord::Base.transaction do
      ActionCable.server.broadcast("chat_lobby", { text: "rolled back" })
      raise ActiveRecord::Rollback
    end
    ActiveRecord::Base.transaction { ActionCable.server.broadcast("chat_lobby", { text: "committed" }) }

    assert_equal({ "text" => "committed" }, client.receive["message"])
    assert_empty client.drain(window: 0.5)
  end

  test "a broadcast that excludes a client skips it" do
    assert_excluded_through_the_broadcaster(*lobby_pair)
  end
end
