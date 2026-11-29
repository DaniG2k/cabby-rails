require "test_helper"
require "tmpdir"
require "open3"
require_relative "../../rakelib/client_vendor"

# rake client:vendor: copies the single-file build from a cabby-web checkout into the gem.
class ClientVendorTest < Minitest::Test
  BANNER = "/*! @cabby/web 9.9.9 | MIT License | https://github.com/DaniG2k/cabby-web */"

  def setup
    @dir = Dir.mktmpdir("cabby-web-checkout")
    @target = File.join(@dir, "out", "cabby-web.min.js")
    write("package.json", JSON.generate(name: "@cabby/web", version: "9.9.9"))
    write(".gitignore", "dist/\n")
    write("dist/cabby-web.min.js", "#{BANNER}\nexport{};\n")
    git("init", "-q")
    git("add", ".")
    git("commit", "-q", "-m", "fixture")
    @commit = git("rev-parse", "HEAD").strip
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def test_copies_the_file_and_records_the_commit
    ClientVendor.new(checkout: @dir, version: "9.9.9", target: @target).call

    assert_equal "#{BANNER.delete_suffix(" */")} | commit #{@commit} */\nexport{};\n", File.read(@target)
  end

  def test_refuses_another_version
    error = assert_raises(ClientVendor::Error) { vendor(version: "1.0.0") }

    assert_includes error.message, "9.9.9"
    refute_path_exists @target
  end

  def test_refuses_a_checkout_with_uncommitted_changes
    write("package.json", JSON.generate(name: "@cabby/web", version: "9.9.9", extra: true))

    assert_raises(ClientVendor::Error) { vendor }
  end

  def test_refuses_a_missing_or_unbuilt_file
    FileUtils.rm(File.join(@dir, "dist/cabby-web.min.js"))

    error = assert_raises(ClientVendor::Error) { vendor }
    assert_includes error.message, "npm run build"
  end

  def test_refuses_a_file_built_for_another_version
    write("dist/cabby-web.min.js", "#{BANNER.sub("9.9.9", "9.9.8")}\nexport{};\n")

    assert_raises(ClientVendor::Error) { vendor }
  end

  private

  def vendor(version: "9.9.9") = ClientVendor.new(checkout: @dir, version: version, target: @target).call

  def write(path, content)
    full = File.join(@dir, path)
    FileUtils.mkdir_p(File.dirname(full))
    File.write(full, content)
  end

  def git(*args)
    out, status = Open3.capture2e("git", "-C", @dir, "-c", "user.name=Test", "-c", "user.email=test@example.com",
                                  *args)
    raise out unless status.success?

    out
  end
end
