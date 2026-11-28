require "test_helper"
require "securerandom"
require "support/end_to_end"

class RemoteDisconnectTest < ActiveSupport::TestCase
  include EndToEnd

  setup do
    skip CabbyServer.skip_message unless CabbyServer.bin
    @previous_config = Cabby.config
    @app = AppServer.new.start
    @clients = []
    secret = SecureRandom.hex(16)
    @cabby = CabbyServer.new("--rpc_host=#{@app.rpc_url}", "--secret=#{secret}", "--broadcast_adapter=http").start
    Cabby.config = Cabby::Config.new("CABBY_SECRET" => secret, "CABBY_BROADCAST_URL" => @cabby.broadcast_url)
  end

  teardown do
    @clients&.each(&:close)
    @cabby&.stop
    @app&.stop
    Cabby.config = @previous_config if @previous_config
  end

  test "remote_connections.where(...).disconnect closes that user's client only" do
    alice = subscribed_client(user_id: 1)
    bob = subscribed_client(user_id: 2)

    ActionCable.server.remote_connections.where(current_user: User.find(1), tenant: nil,
                                                visit: nil).disconnect(reconnect: false)

    message = alice.receive

    assert_equal "disconnect", message["type"]
    assert_equal false, message["reconnect"]
    assert alice.closed?, "alice's socket closes"
    sync(bob)
    refute bob.closed?(timeout: 0.2)
  end

  test "reconnect defaults to true" do
    alice = subscribed_client(user_id: 1)

    ActionCable.server.remote_connections.where(current_user: User.find(1), tenant: nil, visit: nil).disconnect

    message = alice.receive

    assert_equal "disconnect", message["type"]
    assert_equal true, message["reconnect"]
  end
end
