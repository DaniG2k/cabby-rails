require "test_helper"

class CurrentSidTest < ActionDispatch::IntegrationTest
  test "the session id of the call is available to app code and cleared after it" do
    assert_nil Cabby::Rails.current_sid

    answer = rpc(:command, { "command" => "message", "identifier" => identifier("ChatChannel", room: "lobby"),
                             "connection_identifiers" => "{}", "data" => { action: "whoami" }.to_json,
                             "env" => cable_env(istate: { "room" => '"lobby"' }) },
                 "X-Anycable-Meta-Sid" => "sid-42")

    assert_equal "sid-42", transmissions(answer).first.dig("message", "sid")
    assert_nil Cabby::Rails.current_sid
  end
end
