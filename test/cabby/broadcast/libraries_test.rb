require "test_helper"

# Client libraries are the app's: a missing one is named.
class BroadcastLibrariesTest < Minitest::Test
  def test_a_missing_library_names_the_gem_to_add
    error = assert_raises(Cabby::ConfigurationError) do
      Cabby::Broadcast.require_library("cabby_no_such_library", "no-such-gem", "nats")
    end

    assert_equal "the nats broadcaster needs the no-such-gem gem: add it to the Gemfile", error.message
  end

  def test_each_adapter_builds_its_broadcaster
    { "redisx" => "Redisx", "redis" => "Redis", "nats" => "NATS", "postgres" => "Postgres" }.each do |adapter, name|
      require "active_record" if adapter == "postgres"
      broadcaster = Cabby::Broadcast.build(Cabby::Config.new("CABBY_BROADCAST_ADAPTER" => adapter))

      assert_equal "Cabby::Broadcast::#{name}", broadcaster.class.name
      broadcaster.shutdown
    end
  end
end
