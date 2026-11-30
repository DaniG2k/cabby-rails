require "test_helper"

# The app's own channel tests run on Action Cable's test stub, with no server: whisper: and
# join_presence work there too.
class WhisperChannelTestCaseTest < ActionCable::Channel::TestCase
  tests WhisperChannel

  test "whisper: true streams as usual" do
    stub_connection current_user: User.find(1)
    subscribe room: "lobby", whisper: true

    assert_has_stream "typing_lobby"
    perform :follow_user

    assert_has_stream_for User.find(1)
  end
end

class PresenceChannelTestCaseTest < ActionCable::Channel::TestCase
  tests PresenceChannel

  test "join_presence finds the first stream" do
    stub_connection current_user: User.find(1)
    subscribe room: "lobby"

    assert_predicate subscription, :confirmed?
    assert_equal ["presence_lobby"], subscription.streams
    assert_equal({ type: "join", id: "1", info: '{"name":"alice"}' }, subscription.cabby_presence)
  end
end
