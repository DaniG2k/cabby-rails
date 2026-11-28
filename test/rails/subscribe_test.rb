require "test_helper"

class SubscribeTest < ActionDispatch::IntegrationTest
  ALICE = '{"current_user":{"_cabby_gid":"gid://dummy/User/1"}}'.freeze

  test "subscribed with stream_from answers the stream and the confirmation" do
    id = identifier("ChatChannel", room: "lobby")
    answer = command("subscribe", id, identifiers: ALICE)

    assert_equal RpcHelpers::STATUS[:success], answer["status"]
    assert_equal ["chat_lobby"], answer["streams"]
    assert_equal [], answer["stopped_streams"]
    assert_equal false, answer["stop_streams"]
    assert_equal false, answer["disconnect"]
    assert_equal [{ "identifier" => id, "type" => "confirm_subscription" }], transmissions(answer)
    assert_equal({ "room" => '"lobby"' }, answer["env"]["istate"])
  end

  test "a command answer has the contract's snake_case keys" do
    answer = command("subscribe", identifier("ChatChannel", room: "lobby"), identifiers: ALICE)

    assert_equal %w[disconnect env error_msg status stop_streams stopped_streams streams transmissions],
                 answer.keys.sort
    assert_equal %w[cstate istate], answer["env"].keys.sort
  end

  test "stream_for a record" do
    answer = command("subscribe", identifier("UserChannel"), identifiers: ALICE)

    assert_equal [UserChannel.broadcasting_for(User.find(1))], answer["streams"]
  end

  test "several streams" do
    answer = command("subscribe", identifier("MultiChannel"), identifiers: ALICE)

    assert_equal ["first", "second", MultiChannel.broadcasting_for(User.find(1))], answer["streams"]
    assert_equal(1, transmissions(answer).count { |t| t["type"] == "confirm_subscription" })
  end

  test "transmit in subscribed comes before the confirmation" do
    id = identifier("ChatChannel", room: "lobby", greet: true)
    answer = command("subscribe", id, identifiers: ALICE)

    assert_equal [{ "identifier" => id, "message" => { "greeting" => "hello alice" } },
                  { "identifier" => id, "type" => "confirm_subscription" }], transmissions(answer)
  end

  test "reject answers failure with the rejection" do
    id = identifier("RejectingChannel")
    answer = command("subscribe", id, identifiers: ALICE)

    assert_equal RpcHelpers::STATUS[:failure], answer["status"]
    assert_equal [], answer["streams"]
    assert_equal true, answer["stop_streams"]
    assert_equal [{ "identifier" => id, "type" => "reject_subscription" }], transmissions(answer)
  end

  test "a rejected subscription starts no streams" do
    id = identifier("LateRejectChannel", room: "vault")
    answer = command("subscribe", id, identifiers: ALICE)

    assert_equal RpcHelpers::STATUS[:failure], answer["status"]
    assert_equal [], answer["streams"]
    assert_equal true, answer["stop_streams"]
    assert_equal [{ "identifier" => id, "message" => { "note" => "before reject" } },
                  { "identifier" => id, "type" => "reject_subscription" }], transmissions(answer)
    assert Events.wait_for(:unsubscribed), "Action Cable runs unsubscribed for a rejected subscription"
  end

  test "a rejected subscription starts no streams, even when the channel keeps its streams on unsubscribe" do
    id = identifier("StickyRejectChannel")
    answer = command("subscribe", id, identifiers: ALICE)

    assert_equal RpcHelpers::STATUS[:failure], answer["status"]
    assert_equal [], answer["streams"]
    assert_equal [], answer["stopped_streams"]
    assert_equal true, answer["stop_streams"]
    assert_equal({}, answer["env"]["istate"])
    assert_equal [{ "identifier" => id, "type" => "reject_subscription" }], transmissions(answer)
  end

  test "an unknown channel class answers failure with the rejection" do
    [identifier("MissingChannel"), identifier("User"), identifier("Kernel"), "not json", ""].each do |id|
      answer = command("subscribe", id, identifiers: ALICE)

      assert_equal RpcHelpers::STATUS[:failure], answer["status"], id
      assert_equal [], answer["streams"]
      assert_equal [{ "identifier" => id, "type" => "reject_subscription" }], transmissions(answer)
      assert_match(/Subscription class not found/, answer["error_msg"])
    end
  end

  test "a channel raising in subscribed answers error, starts no streams and is reported" do
    answer = nil
    assert_error_reported(RuntimeError) do
      answer = command("subscribe", identifier("RaisingChannel"), identifiers: ALICE)
    end

    assert_equal RpcHelpers::STATUS[:error], answer["status"]
    assert_equal "subscribe failed", answer["error_msg"]
    assert_equal [], answer["streams"]
    assert_empty answer["transmissions"]
  end

  test "an exception the connection's rescue_from handles in subscribed answers failure" do
    id = identifier("HandledSubscribeChannel")
    answer = nil
    assert_no_error_reported { answer = command("subscribe", id, identifiers: ALICE) }

    assert_equal RpcHelpers::STATUS[:failure], answer["status"]
    assert_equal [], answer["streams"]
    assert_equal true, answer["stop_streams"]
    assert_equal({}, answer["env"]["istate"])
    assert_equal [{ "identifier" => id, "message" => { "before" => true } },
                  { "type" => "handled", "message" => "handled in subscribed" }], transmissions(answer)
  end

  test "the connection's command callbacks run with its identifiers restored" do
    command("subscribe", identifier("ChatChannel", room: "lobby"), identifiers: ALICE)

    assert_equal 1, Events.wait_for(:before_command)[:user]
  end

  test "an unknown command answers error" do
    answer = command("dance", identifier("ChatChannel"), identifiers: ALICE)

    assert_equal RpcHelpers::STATUS[:error], answer["status"]
    assert_match(/dance/, answer["error_msg"])
  end
end
