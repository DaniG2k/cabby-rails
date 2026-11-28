require "test_helper"

class MessageTest < ActionDispatch::IntegrationTest
  ALICE = '{"current_user":{"_cabby_gid":"gid://dummy/User/1"}}'.freeze
  LOBBY = { "room" => '"lobby"' }.freeze

  setup { @id = identifier("ChatChannel", room: "lobby") }

  test "an action with data transmits" do
    answer = perform("speak", "text" => "hi")

    assert_equal RpcHelpers::STATUS[:success], answer["status"]
    assert_equal [{ "identifier" => @id, "message" => { "text" => "hi", "room" => "lobby", "user" => "alice" } }],
                 transmissions(answer)
    assert_equal [], answer["streams"]
    assert_equal false, answer["stop_streams"]
  end

  test "an action that starts a stream" do
    answer = perform("follow", "room" => "other")

    assert_equal ["chat_other"], answer["streams"]
  end

  test "stop_stream_from stops a stream started in an earlier call" do
    answer = perform("leave", "room" => "lobby")

    assert_equal ["chat_lobby"], answer["stopped_streams"]
    assert_equal [], answer["streams"]
    assert_equal false, answer["stop_streams"]
  end

  test "stop_stream_for" do
    answer = command("message", identifier("UserChannel"), identifiers: ALICE, data: { "action" => "stop" })

    assert_equal [UserChannel.broadcasting_for(User.find(1))], answer["stopped_streams"]
  end

  test "stop_all_streams" do
    answer = perform("leave_all")

    assert_equal true, answer["stop_streams"]
  end

  test "an unknown action answers failure" do
    answer = perform("nope")

    assert_equal RpcHelpers::STATUS[:failure], answer["status"]
    assert_equal "Unable to process ChatChannel#nope", answer["error_msg"]
    assert_empty answer["transmissions"]
  end

  test "Action Cable's own methods are not actions" do
    %w[stream_from perform_action transmit unsubscribe_from_channel].each do |action|
      assert_equal RpcHelpers::STATUS[:failure], perform(action)["status"], action
    end
  end

  test "an action raising answers error with the message and is reported" do
    answer = nil
    assert_error_reported(ArgumentError) { answer = perform("boom") }

    assert_equal RpcHelpers::STATUS[:error], answer["status"]
    assert_equal "boom in an action", answer["error_msg"]
  end

  test "a channel's rescue_from handles its exceptions" do
    answer = command("message", identifier("RescuingChannel"), identifiers: ALICE,
                                                               data: { "action" => "fetch_missing" })

    assert_equal RpcHelpers::STATUS[:success], answer["status"]
    assert_match(/missing/, transmissions(answer).first["message"]["rescued"])
  end

  test "an exception the connection's rescue_from handles completes the action" do
    answer = nil
    assert_no_error_reported { answer = perform("handled_boom") }

    assert_equal RpcHelpers::STATUS[:success], answer["status"]
    assert_equal ["chat_handled"], answer["streams"]
    assert_equal [{ "identifier" => @id, "message" => { "before" => true } },
                  { "type" => "handled", "message" => "handled in an action" }], transmissions(answer)
    assert_equal({ "room" => '"handled"' }, answer["env"]["istate"])
  end

  test "connection.close from a channel answers disconnect" do
    answer = perform("kick")

    assert_equal RpcHelpers::STATUS[:success], answer["status"]
    assert_equal true, answer["disconnect"]
    assert_equal [{ "type" => "disconnect", "reason" => "kicked", "reconnect" => false }], transmissions(answer)
  end

  test "data that is not a JSON object answers error" do
    payload = { "command" => "message", "identifier" => @id, "connection_identifiers" => ALICE,
                "data" => "not json", "env" => cable_env(istate: LOBBY) }

    assert_equal RpcHelpers::STATUS[:error], rpc(:command, payload)["status"]
    assert_equal RpcHelpers::STATUS[:error], rpc(:command, payload.merge("data" => "[1]"))["status"]
  end

  test "a message to an unknown channel answers failure" do
    answer = command("message", identifier("MissingChannel"), identifiers: ALICE, data: { "action" => "x" })

    assert_equal RpcHelpers::STATUS[:failure], answer["status"]
  end

  private

  def perform(action, data = {})
    command("message", @id, identifiers: ALICE, data: data.merge("action" => action), istate: LOBBY)
  end
end
