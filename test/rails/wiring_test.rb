require "test_helper"

# What the Railtie gives Action Cable and Turbo when adapter: cabby is set.
class WiringTest < ActiveSupport::TestCase
  test "the Action Cable URL comes from url when the app has not set one" do
    server_config = server_config(adapter: "cabby")

    Cabby::Rails::Wiring.action_cable_url(server_config,
                                          Cabby::Config.new("CABBY_URL" => "wss://cabby.example.com/cable"))

    assert_equal "wss://cabby.example.com/cable", server_config.url
  end

  test "a URL the app set is left alone" do
    server_config = server_config(adapter: "cabby", url: "wss://mine.example.com/cable")

    Cabby::Rails::Wiring.action_cable_url(server_config,
                                          Cabby::Config.new("CABBY_URL" => "wss://cabby.example.com/cable"))

    assert_equal "wss://mine.example.com/cable", server_config.url
  end

  test "another adapter, or no url, changes nothing" do
    other = server_config(adapter: "redis")
    Cabby::Rails::Wiring.action_cable_url(other, Cabby::Config.new("CABBY_URL" => "wss://cabby.example.com/cable"))
    unset = server_config(adapter: "cabby")
    Cabby::Rails::Wiring.action_cable_url(unset, Cabby::Config.new({}))

    assert_nil other.url
    assert_nil unset.url
  end

  test "Turbo gets the key the server's --turbo_streams verifies with" do
    turbo = ActiveSupport::OrderedOptions.new
    Cabby::Rails::Wiring.turbo_verifier_key(turbo,
                                            Cabby::Config.new("CABBY_SECRET" => "app",
                                                              "CABBY_STREAMS_SECRET" => "streams"))

    assert_equal "streams", turbo.signed_stream_verifier_key
  end

  test "a key the app gave Turbo is left alone" do
    turbo = ActiveSupport::OrderedOptions.new
    turbo.signed_stream_verifier_key = "the app's"
    Cabby::Rails::Wiring.turbo_verifier_key(turbo, Cabby::Config.new("CABBY_SECRET" => "app"))

    assert_equal "the app's", turbo.signed_stream_verifier_key
  end

  test "turbo_streams: false, or no key, changes nothing" do
    off = ActiveSupport::OrderedOptions.new
    Cabby::Rails::Wiring.turbo_verifier_key(off,
                                            Cabby::Config.new("CABBY_SECRET" => "app",
                                                              "CABBY_TURBO_STREAMS" => "false"))
    none = ActiveSupport::OrderedOptions.new
    Cabby::Rails::Wiring.turbo_verifier_key(none, Cabby::Config.new({}))

    assert_nil off.signed_stream_verifier_key
    assert_nil none.signed_stream_verifier_key
  end

  test "turbo_streams_secret: none gives Turbo no key, not the secret" do
    turbo = ActiveSupport::OrderedOptions.new
    Cabby::Rails::Wiring.turbo_verifier_key(turbo,
                                            Cabby::Config.new("CABBY_SECRET" => "app",
                                                              "CABBY_TURBO_STREAMS_SECRET" => "none"))

    assert_nil turbo.signed_stream_verifier_key
  end

  test "the dummy app booted with Turbo on the key from its config/cabby.yml" do
    assert_equal "dummy-turbo-key", Turbo.signed_stream_verifier_key
  end

  test "each RPC call is instrumented" do
    calls = []
    subscriber = ActiveSupport::Notifications.subscribe("rpc.cabby") { |*, payload| calls << payload }
    Rack::MockRequest.new(Cabby::Rails::RPC).post("/disconnect", input: "{}", "HTTP_X_CABBY_META_SID" => "s1")

    assert_equal [{ call: "disconnect", sid: "s1" }], calls
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber)
  end

  private

  def server_config(adapter:, url: nil)
    ActionCable::Server::Configuration.new.tap do |config|
      config.cable = { "adapter" => adapter }.with_indifferent_access
      config.url = url
    end
  end
end
