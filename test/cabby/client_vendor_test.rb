require "test_helper"
require "tmpdir"
require "open3"
require_relative "../../rakelib/client_vendor"

# rake client:vendor: copies the single-file builds (the client and its Turbo stream source) from
# a cabby-web checkout into the gem.
class ClientVendorTest < Minitest::Test
  FILES = { "cabby-web.min.js" => "@cabby/web", "cabby-web-turbo.min.js" => "@cabby/web/turbo" }.freeze

  def setup
    @dir = Dir.mktmpdir("cabby-web-checkout")
    @target = File.join(@dir, "out")
    write("package.json", JSON.generate(name: "@cabby/web", version: "9.9.9"))
    write(".gitignore", "dist/\n")
    FILES.each { |file, name| write("dist/#{file}", "#{banner(name)}\nexport{};\n") }
    git("init", "-q")
    git("add", ".")
    git("commit", "-q", "-m", "fixture")
    @commit = git("rev-parse", "HEAD").strip
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def test_copies_both_files_and_records_the_commit_in_each
    ClientVendor.new(checkout: @dir, version: "9.9.9", target: @target).call

    assert_equal FILES.keys.sort, Dir.children(@target).sort
    FILES.each do |file, name|
      assert_equal "#{banner(name).delete_suffix(" */")} | commit #{@commit} */\nexport{};\n",
                   File.read(File.join(@target, file))
    end
  end

  def test_the_files_are_the_ones_the_gem_carries
    assert_equal FILES.invert, ClientVendor::FILES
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

  def test_refuses_a_missing_or_unbuilt_file_and_writes_neither
    FILES.each_key do |file|
      path = File.join(@dir, "dist", file)
      FileUtils.mv(path, "#{path}.moved")

      error = assert_raises(ClientVendor::Error) { vendor }
      assert_includes error.message, "npm run build"
      refute_path_exists @target
      FileUtils.mv("#{path}.moved", path)
    end
  end

  def test_refuses_a_file_built_for_another_version_and_writes_neither
    write("dist/cabby-web-turbo.min.js", "#{banner("@cabby/web/turbo").sub("9.9.9", "9.9.8")}\nexport{};\n")

    assert_raises(ClientVendor::Error) { vendor }
    refute_path_exists @target
  end

  private

  def banner(name) = "/*! #{name} 9.9.9 | MIT License | https://github.com/DaniG2k/cabby-web */"

  def vendor(version: "9.9.9") = ClientVendor.new(checkout: @dir, version: version, target: @target).call

  def write(path, content)
    full = File.join(@dir, path)
    FileUtils.mkdir_p(File.dirname(full))
    File.write(full, content)
  end

  def git(*)
    out, status = Open3.capture2e("git", "-C", @dir, "-c", "user.name=Test", "-c", "user.email=test@example.com", *)
    raise out unless status.success?

    out
  end
end
