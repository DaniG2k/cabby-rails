require "test_helper"
require "open3"
require "support/service_end_to_end"
require "support/skill_files"

# The skill's check (references/check.md): scripts/watch.mjs, run with Node.js against a real
# cabby, sees a broadcast from the app on a signed stream.
class SkillCheckEndToEndTest < ActiveSupport::TestCase
  include ServiceEndToEnd

  WATCH = File.join(SkillFiles::ROOT, "scripts/watch.mjs")

  setup do
    @node = ChildProcess.executable("NODE_BIN", "node")
    skip ChildProcess.missing("NODE_BIN", "node") unless @node
    _, status = Open3.capture2e(@node, "-e", "process.exit(typeof WebSocket === 'function' ? 0 : 1)")
    skip "#{@node} has no global WebSocket" unless status.success?

    start_cabby(["--broadcast_adapter=http"])
    Cabby.config.broadcast_url = @cabby.broadcast_url
    @url = "#{@cabby.ws_url}?jid=#{Cabby.jwt(current_user: User.find(1))}"
  end

  test "it subscribes, tells when to broadcast, and exits 0 with the broadcast" do
    Open3.popen2e(@node, WATCH, @url, Cabby.sign_stream("cabby-check"), "10") do |_stdin, output, process|
      printed = read_until(output, "subscribed: broadcast now")
      Cabby.broadcast("cabby-check", { ok: true })
      printed += output.read

      assert_equal 0, process.value.exitstatus, printed
      assert_match(/"type":"welcome"/, printed)
      assert_match(/"message":\{"ok":true\}/, printed)
    end
  end

  test "it exits 1 when the name is refused" do
    tampered = "#{Cabby.sign_stream("cabby-check").split("--").first}--0"
    printed, status = Open3.capture2e(@node, WATCH, @url, tampered, "10")

    assert_equal 1, status.exitstatus, printed
    assert_match(/"type":"reject_subscription"/, printed)
  end

  test "it exits 2 without its arguments" do
    printed, status = Open3.capture2e(@node, WATCH)

    assert_equal 2, status.exitstatus
    assert_match(/\Ausage: node watch\.mjs/, printed)
  end

  private

  # What the process printed up to and including `line`.
  def read_until(output, line, timeout: 10)
    printed = +""
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
    until printed.include?(line)
      remaining = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
      flunk "no #{line.inspect} within #{timeout} s:\n#{printed}\n#{@cabby.log_text}" unless remaining.positive?
      printed << output.readpartial(4096) if output.wait_readable(remaining)
    end
    printed
  end
end
