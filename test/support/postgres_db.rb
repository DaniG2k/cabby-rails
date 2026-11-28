require "securerandom"

# The tests' own database, cabby_rails_test, on the local server (socket in /tmp, port 5432).
# Each test process works in a schema of its own, so copies of the suite can run at once; the
# schema is dropped at the end, and the database too once no other copy is using it.
module PostgresDb
  DATABASE = "cabby_rails_test".freeze
  HOST = ENV.fetch("CABBY_TEST_PGHOST", "/tmp")
  PORT = Integer(ENV.fetch("CABBY_TEST_PGPORT", "5432"))

  class << self
    def available?
      return @available if defined?(@available)

      @available = begin
        require "pg"
        PG.connect(host: HOST, port: PORT, dbname: "postgres").close
        true
      rescue LoadError, StandardError
        false
      end
    end

    def skip_message = "no PostgreSQL at #{HOST}:#{PORT} (set CABBY_TEST_PGHOST / CABBY_TEST_PGPORT)"

    # A fresh schema in the tests' database.
    def schema
      @schema ||= begin
        create_database
        name = "cabby_test_#{Process.pid}_#{SecureRandom.hex(3)}"
        with_connection(DATABASE) { |c| c.exec(%(CREATE SCHEMA "#{name}")) }
        name
      end
    end

    def url = "postgres://#{ENV.fetch("USER")}@localhost:#{PORT}/#{DATABASE}?sslmode=disable"

    def active_record_config = { adapter: "postgresql", host: HOST, port: PORT, database: DATABASE }

    def with_connection(dbname)
      connection = PG.connect(host: HOST, port: PORT, dbname: dbname)
      connection.set_notice_processor { nil }
      yield connection
    ensure
      connection&.close
    end

    # Servers and connections that use the database go first.
    def cleanup
      return unless @schema

      ChildProcess.stop_all if defined?(ChildProcess)
      ActiveRecord::Base.connection_handler.connection_pool_list.each(&:disconnect!) if defined?(ActiveRecord::Base)
      drop(@schema)
      @schema = nil
    end

    private

    def create_database
      with_connection("postgres") do |c|
        exists = c.exec_params("SELECT 1 FROM pg_database WHERE datname = $1", [DATABASE]).ntuples.positive?
        c.exec(%(CREATE DATABASE "#{DATABASE}")) unless exists
      end
    rescue PG::DuplicateDatabase
      nil
    end

    def drop(name)
      with_connection(DATABASE) { |c| c.exec(%(DROP SCHEMA IF EXISTS "#{name}" CASCADE)) }
      with_connection("postgres") { |c| c.exec(%(DROP DATABASE IF EXISTS "#{DATABASE}")) }
    rescue PG::Error
      # Another copy of the suite is still using the database; the last one drops it.
      nil
    end
  end
end

Minitest.after_run { PostgresDb.cleanup }
