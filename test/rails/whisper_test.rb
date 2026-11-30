require "test_helper"

class WhisperTest < ActionDispatch::IntegrationTest
  ALICE = '{"current_user":{"_cabby_gid":"gid://dummy/User/1"}}'.freeze
  WHISPERING = { "$w" => "typing_lobby" }.freeze

  setup { @id = identifier("WhisperChannel", room: "lobby", whisper: true) }

  test "stream_from with whisper: true keeps the whisper stream in the state" do
    answer = command("subscribe", @id, identifiers: ALICE)

    assert_equal ["typing_lobby"], answer["streams"]
    assert_equal({ "$w" => "typing_lobby" }, answer["env"]["istate"])
  end

  test "without whisper: true there is no whisper stream" do
    answer = command("subscribe", identifier("WhisperChannel", room: "lobby"), identifiers: ALICE)

    assert_equal ["typing_lobby"], answer["streams"]
    assert_equal({}, answer["env"]["istate"])
  end

  test "stream_for with whisper: true" do
    answer = perform("follow_user")

    stream = WhisperChannel.broadcasting_for(User.find(1))

    assert_equal [stream], answer["streams"]
    assert_equal({ "$w" => stream }, answer["env"]["istate"])
  end

  test "a later whisper stream takes the place of the earlier one" do
    answer = perform("follow", "stream" => "typing_other")

    assert_equal({ "$w" => "typing_other" }, answer["env"]["istate"])
  end

  test "stopping the whisper stream stops the whispers" do
    answer = perform("stop", "stream" => "typing_lobby")

    assert_equal ["typing_lobby"], answer["stopped_streams"]
    assert_equal({ "$w" => "" }, answer["env"]["istate"])
  end

  test "stopping another stream keeps the whispers" do
    answer = perform("stop", "stream" => "typing_other")

    assert_equal({}, answer["env"]["istate"])
  end

  test "stop_all_streams stops the whispers" do
    answer = perform("stop_all")

    assert_equal true, answer["stop_streams"]
    assert_equal({ "$w" => "" }, answer["env"]["istate"])
  end

  private

  def perform(action, data = {})
    command("message", @id, identifiers: ALICE, istate: WHISPERING, data: data.merge("action" => action))
  end
end
