require "test_helper"

class PresenceTest < ActionDispatch::IntegrationTest
  ALICE = '{"current_user":{"_cabby_gid":"gid://dummy/User/1"}}'.freeze
  JOINED = { "$p" => "presence_lobby" }.freeze

  setup { @id = identifier("PresenceChannel", room: "lobby") }

  test "join_presence in subscribed: the stream, the presence stream in the state, and the join" do
    answer = command("subscribe", @id, identifiers: ALICE)

    assert_equal RpcHelpers::STATUS[:success], answer["status"]
    assert_equal ["presence_lobby"], answer["streams"]
    assert_equal({ "$p" => "presence_lobby" }, answer["env"]["istate"])
    assert_equal({ "type" => "join", "id" => "1", "info" => '{"name":"alice"}' }, answer["presence"])
  end

  test "leave_presence sends the id as a string" do
    answer = perform("leave")

    assert_equal RpcHelpers::STATUS[:success], answer["status"]
    assert_equal({ "type" => "leave", "id" => "1" }, answer["presence"])
    assert_equal({}, answer["env"]["istate"], "the presence stream stays as the server has it")
  end

  test "join_presence with a stream, an id and info of its own" do
    answer = perform("join_as", "room" => "other", "id" => 42, "info" => "Ada")

    assert_equal ["presence_other"], answer["streams"]
    assert_equal({ "$p" => "presence_other" }, answer["env"]["istate"])
    assert_equal({ "type" => "join", "id" => "42", "info" => '"Ada"' }, answer["presence"])
  end

  test "joining the presence stream the server already has changes no state" do
    answer = perform("join_as", "room" => "lobby", "id" => 1)

    assert_equal({}, answer["env"]["istate"])
    assert_equal "join", answer.dig("presence", "type")
  end

  test "join_presence with no stream started in the call answers error" do
    answer = perform("join_again")

    assert_equal RpcHelpers::STATUS[:error], answer["status"]
    assert_match(/join_presence needs a stream/, answer["error_msg"])
    assert_nil answer["presence"]
  end

  test "join_presence without user_presence_id or an id answers error" do
    chat = identifier("ChatChannel", room: "lobby")
    answer = command("message", chat, identifiers: ALICE, data: { "action" => "join_room" })

    assert_equal RpcHelpers::STATUS[:error], answer["status"]
    assert_match(/needs an id/, answer["error_msg"])
  end

  test "an answer without presence has no presence key" do
    answer = command("subscribe", identifier("ChatChannel", room: "lobby"), identifiers: ALICE)

    refute answer.key?("presence")
  end

  test "unsubscribe sends no leave: the server removes the member itself" do
    answer = command("unsubscribe", @id, identifiers: ALICE, istate: JOINED)

    assert_equal RpcHelpers::STATUS[:success], answer["status"]
    refute answer.key?("presence")
  end

  test "the presence methods are not actions a client can perform" do
    %w[join_presence leave_presence user_presence_id user_presence_info].each do |action|
      assert_equal RpcHelpers::STATUS[:failure], perform(action)["status"], action
    end
  end

  private

  def perform(action, data = {})
    command("message", @id, identifiers: ALICE, istate: JOINED, data: data.merge("action" => action))
  end
end
