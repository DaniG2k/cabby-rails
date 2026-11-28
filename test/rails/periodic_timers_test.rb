require "test_helper"

class PeriodicTimersTest < ActionDispatch::IntegrationTest
  test "periodically is not run; one warning per channel class" do
    2.times do
      answer = command("subscribe", identifier("TickerChannel"), identifiers: "{}")

      assert_equal RpcHelpers::STATUS[:success], answer["status"]
      assert_equal ["ticker"], answer["streams"]
    end

    assert_nil Events.wait_for(:tick, timeout: 1.2)
    assert_equal 1, log_output.scan(/TickerChannel.*periodically/).size, log_output
  end
end
