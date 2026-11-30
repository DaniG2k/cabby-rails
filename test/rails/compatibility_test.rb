require "test_helper"
require "open3"

class CompatibilityTest < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)

  # The checks change every channel of the process, so they run in a process of their own.
  def test_the_runtime_checks
    out, status = Open3.capture2e(RbConfig.ruby, "-Itest", "-Ilib", "test/compatibility/runtime_checks.rb",
                                  chdir: ROOT)

    assert_predicate status, :success?, out
    assert_match(/ 0 failures, 0 errors, 0 skips/, out)
  end
end
