require "test_helper"

class DisconnectTest < ActionDispatch::IntegrationTest
  ALICE = '{"current_user":{"_cabby_gid":"gid://dummy/User/1"},"tenant":"acme"}'.freeze

  test "unsubscribe runs unsubscribed and stops the streams" do
    id = identifier("ChatChannel", room: "lobby")
    answer = command("unsubscribe", id, identifiers: ALICE, istate: { "room" => '"lobby"' })

    assert_equal RpcHelpers::STATUS[:success], answer["status"]
    assert_equal true, answer["stop_streams"]
    assert_equal [], answer["streams"]
    assert_equal({ "channel" => "chat", "room" => "lobby", "user" => 1, "member" => nil, "settings" => nil },
                 Events.wait_for(:unsubscribed).except(:event).stringify_keys)
  end

  test "an exception the connection's rescue_from handles in unsubscribed completes the unsubscribe" do
    answer = nil
    assert_no_error_reported do
      answer = command("unsubscribe", identifier("HandledUnsubscribeChannel"), identifiers: ALICE)
    end

    assert_equal RpcHelpers::STATUS[:success], answer["status"]
    assert_equal true, answer["stop_streams"]
    assert_equal [{ "type" => "handled", "message" => "handled in unsubscribed" }], transmissions(answer)
  end

  test "disconnect runs each subscription's unsubscribed, then the connection's disconnect" do
    chat = identifier("ChatChannel", room: "lobby")
    user = identifier("UserChannel")
    istate = { chat => { "room" => '"lobby"', "member" => '{"_cabby_gid":"gid://dummy/User/2"}' }.to_json }

    answer = rpc(:disconnect, "identifiers" => ALICE, "subscriptions" => [chat, user],
                              "env" => cable_env(cstate: { "locale" => '"fr"' }, istate: istate))

    assert_equal({ "status" => 1, "error_msg" => "" }, answer)
    assert_equal([
                   { event: "unsubscribed", channel: "chat", room: "lobby", user: 1, member: 2, settings: nil },
                   { event: "unsubscribed", channel: "user", user: 1 },
                   { event: "disconnect", user: 1, tenant: "acme", locale: "fr" }
                 ], Events.all.reject { |e| e[:event] == "before_command" })
  end

  test "an exception in one unsubscribed does not stop the others; the answer is error" do
    chat = identifier("ChatChannel", room: "lobby")
    answer = nil
    assert_error_reported(RuntimeError) do
      answer = rpc(:disconnect, "identifiers" => ALICE, "subscriptions" => [identifier("RaisingChannel"), chat],
                                "env" => cable_env)
    end

    assert_equal RpcHelpers::STATUS[:error], answer["status"]
    assert_equal "unsubscribe failed", answer["error_msg"]
    assert_equal %w[unsubscribed disconnect], Events.all.pluck(:event)
  end

  test "unknown subscriptions are skipped" do
    answer = rpc(:disconnect, "identifiers" => ALICE, "subscriptions" => [identifier("MissingChannel"), "nope"],
                              "env" => cable_env(istate: { "nope" => "not json" }))

    assert_equal RpcHelpers::STATUS[:success], answer["status"]
    assert_equal %w[disconnect], Events.all.pluck(:event)
  end
end
