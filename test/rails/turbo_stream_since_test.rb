require "test_helper"

# `since` on turbo_stream_from: the setting, the option per call, and Turbo's own tag without it.
class TurboStreamSinceTest < ActionView::TestCase
  include CabbyTestHelpers
  include Turbo::StreamsHelper

  NOW = Time.utc(2026, 11, 30, 12, 0, 0, 999_999.999r)

  test "the setting is off by default: the tag is Turbo's own" do
    with_cabby_config do
      assert_equal turbo_rails("room"), turbo_stream_from("room")
      refute_includes turbo_stream_from("room"), "since"
    end
  end

  test "Turbo's own tag with every option it takes" do
    with_cabby_config do
      assert_equal turbo_rails("room", :messages, channel: "RoomChannel", data: { room_name: "lobby" }, id: "src"),
                   turbo_stream_from("room", :messages, channel: "RoomChannel", data: { room_name: "lobby" }, id: "src")
    end
  end

  test "with the setting, the time of the render in whole seconds, floored" do
    with_cabby_config(turbo_streams_since: true) do
      travel_to(NOW) { assert_equal turbo_rails("room", since: NOW.to_i), turbo_stream_from("room") }
    end
    assert_equal 1_796_040_000, NOW.to_i
  end

  test "CABBY_TURBO_STREAMS_SINCE turns it on" do
    with_cabby_config({ "CABBY_TURBO_STREAMS_SINCE" => "true" }) do
      assert_match(/ since="\d+"/, turbo_stream_from("room"))
    end
  end

  test "since: per call, whatever the setting" do
    with_cabby_config do
      travel_to(NOW) { assert_includes turbo_stream_from("room", since: true), %( since="#{NOW.to_i}") }
      assert_includes turbo_stream_from("room", since: NOW - 60), %( since="#{NOW.to_i - 60}")
      assert_includes turbo_stream_from("room", since: NOW.in_time_zone("Tokyo")), %( since="#{NOW.to_i}")
      assert_includes turbo_stream_from("room", since: 1_796_039_000), ' since="1796039000"'
      assert_includes turbo_stream_from("room", since: 1_796_039_000.9), ' since="1796039000"'
    end
    with_cabby_config(turbo_streams_since: true) do
      assert_equal turbo_rails("room"), turbo_stream_from("room", since: false)
      assert_equal turbo_rails("room"), turbo_stream_from("room", since: nil)
    end
  end

  test "in a controller's view, where Turbo's helpers come from the controller" do
    with_cabby_config(turbo_streams_since: true) do
      travel_to(NOW) do
        html = ActionController::Base.render(inline: "<%= turbo_stream_from :room %>")

        assert_equal turbo_rails(:room, since: NOW.to_i), html
      end
    end
  end

  test "another value is an error" do
    error = assert_raises(ArgumentError) { turbo_stream_from("room", since: "yesterday") }

    assert_includes error.message, %(not "yesterday")
  end

  private

  # What turbo-rails' own helper renders.
  def turbo_rails(...) = method(:turbo_stream_from).super_method.call(...)
end
