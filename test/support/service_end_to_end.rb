require "securerandom"
require "support/end_to_end"

# A real cabby in front of the dummy app, started by each test with the flags it needs: for
# broadcasts through a service (PostgreSQL, Redis, NATS) with the matching broadcaster, or for
# tokens.
module ServiceEndToEnd
  include EndToEnd

  def self.included(base)
    base.setup do
      skip CabbyServer.skip_message unless CabbyServer.bin
      @previous_config = Cabby.config
      @app = AppServer.new.start
      @clients = []
      @name = "cabby_e2e_#{SecureRandom.hex(4)}"
    end

    base.teardown do
      @clients&.each(&:close)
      @cabby&.stop
      @service&.stop
      @app&.stop
      Cabby.config = @previous_config if @previous_config
    end
  end

  private

  def start_cabby(flags = [], settings = {})
    secret = SecureRandom.hex(16)
    @cabby = CabbyServer.new("--rpc_host=#{@app.rpc_url}", "--secret=#{secret}", *flags).start
    Cabby.config = Cabby::Config.new(settings.merge("CABBY_SECRET" => secret))
  end

  # The exclusion travels in the message the broadcaster carries to the server.
  def assert_excluded_through_the_broadcaster(excluded, other)
    assert_only_other_receives(excluded, other, "not to you") do
      ActionCable.server.broadcast("chat_lobby", { text: "not to you" }, exclude_socket: excluded.sid)
    end
  end

  def wait_until(what, timeout: 10)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
    until yield
      if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
        flunk "timed out waiting for #{what}:\n#{@cabby&.log_text}"
      end
      sleep 0.05
    end
  end
end
