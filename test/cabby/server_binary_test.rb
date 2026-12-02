require "test_helper"
require "open3"
require "tmpdir"
require "cabby/server_binary"
require "support/fake_releases"

# What bin/cabby does before it runs the server: installs the pinned release in bin/dist,
# verified against SHA256SUMS, and nothing more once it is there.
class ServerBinaryTest < Minitest::Test
  APPLE_SILICON = %w[arm64 darwin25].freeze

  def setup
    @dir = File.join(Dir.mktmpdir("cabby-dist"), "bin", "dist")
    @listings = 0
    @stderr = $stderr
    $stderr = StringIO.new # what an install says
  end

  def teardown
    $stderr = @stderr
    @releases&.stop
    FileUtils.rm_rf(File.dirname(@dir, 2))
  end

  def test_the_version_this_release_was_tested_with
    assert_equal "0.6.0", Cabby::Rails::SERVER_VERSION
  end

  def test_installs_the_pinned_version_for_the_platform
    serve %w[0.5.7 0.5.8]

    path = binary("0.5.8").path

    assert_equal File.join(@dir, "cabby"), path
    assert File.executable?(path)
    assert_equal "cabby 0.5.8 (fake)\n", IO.popen([path, "--version"], &:read)
    assert_equal %w[/releases/download/v0.5.8/cabby-0.5.8-aarch64-apple-darwin.tar.gz
                    /objects/v0.5.8/cabby-0.5.8-aarch64-apple-darwin.tar.gz
                    /releases/download/v0.5.8/SHA256SUMS /objects/v0.5.8/SHA256SUMS], @releases.requests
    assert_equal 0, @listings, "a full version lists no releases"
    assert_includes $stderr.string, "Installing Cabby 0.5.8 (aarch64-apple-darwin) in #{@dir}"
    assert_equal ["cabby"], Dir.children(@dir), "only the binary is left"
  end

  def test_an_installed_binary_needs_no_network
    serve %w[0.5.8]
    binary("0.5.8").path
    @releases.stop
    @releases = nil

    assert_equal File.join(@dir, "cabby"), binary("0.5.8").path
  end

  def test_another_pinned_version_replaces_the_binary
    serve %w[0.5.7 0.5.8]
    binary("0.5.7").path

    path = binary("0.5.8").path

    assert_equal "cabby 0.5.8 (fake)\n", IO.popen([path, "--version"], &:read)
  end

  def test_a_partial_version_resolves_to_the_latest_patch_release
    serve %w[0.6.0 0.5.10 0.5.9 0.5.11-rc.1 0.4.2]

    path = binary("0.5").path

    assert_equal "cabby 0.5.10 (fake)\n", IO.popen([path, "--version"], &:read)
  end

  def test_a_partial_version_takes_its_minor_releases_only
    serve %w[0.5.11 0.6.0 0.6.1 0.6.2-rc.1 0.60.0 0.7.0]

    path = binary("0.6").path

    assert_equal "cabby 0.6.1 (fake)\n", IO.popen([path, "--version"], &:read)
  end

  def test_an_installed_release_of_another_minor_version_is_replaced
    serve %w[0.5.11 0.6.0]
    binary("0.5").path

    path = binary("0.6").path

    assert_equal "cabby 0.6.0 (fake)\n", IO.popen([path, "--version"], &:read)
  end

  def test_a_partial_version_is_satisfied_by_an_installed_patch_release
    serve %w[0.5.8]
    binary("0.5").path
    requests = @releases.requests.size

    binary("0.5").path

    assert_equal requests, @releases.requests.size
  end

  def test_a_download_that_does_not_match_its_checksum_is_refused
    serve %w[0.5.8], checksums: { "cabby-0.5.8-aarch64-apple-darwin.tar.gz" => "0" * 64 }

    error = assert_raises(Cabby::ServerBinary::Error) { binary("0.5.8").path }

    assert_includes error.message, "cabby-0.5.8-aarch64-apple-darwin.tar.gz does not match its checksum"
    assert_empty Dir.glob("#{@dir}/*"), "nothing is installed"
  end

  def test_a_download_that_sha256sums_does_not_list_is_refused
    serve %w[0.5.8], checksums: { "cabby-0.5.8-aarch64-apple-darwin.tar.gz" => nil }

    error = assert_raises(Cabby::ServerBinary::Error) { binary("0.5.8").path }

    assert_includes error.message, "SHA256SUMS does not list cabby-0.5.8-aarch64-apple-darwin.tar.gz"
    assert_empty Dir.glob("#{@dir}/*"), "nothing is installed"
  end

  def test_a_bad_download_keeps_the_installed_binary
    serve %w[0.5.7 0.5.8], checksums: { "cabby-0.5.8-aarch64-apple-darwin.tar.gz" => "0" * 64 }
    binary("0.5.7").path

    assert_raises(Cabby::ServerBinary::Error) { binary("0.5.8").path }

    assert_equal "cabby 0.5.7 (fake)\n", IO.popen([File.join(@dir, "cabby"), "--version"], &:read)
  end

  def test_an_unknown_version_says_so
    serve %w[0.5.8]

    assert_match(/no Cabby release 0\.9\.9/, assert_raises(Cabby::ServerBinary::Error) { binary("0.9.9").path }.message)
    assert_match(/no Cabby release 0\.9\b/, assert_raises(Cabby::ServerBinary::Error) { binary("0.9").path }.message)
  end

  def test_the_releases_are_listed_from_the_repository_tags_with_git
    repository = git_repository(%w[v0.5.8 v0.5.10 v0.5.11-rc.1 v0.6.0 latest])

    assert_equal %w[latest v0.5.10 v0.5.11-rc.1 v0.5.8 v0.6.0],
                 Cabby::ServerBinary.git_tags("file://#{repository}").sort
  end

  def test_a_listing_that_fails_says_to_pin_a_full_version
    error = assert_raises(Cabby::ServerBinary::Error) do
      Cabby::ServerBinary.git_tags("file://#{File.dirname(@dir)}/no-such-repository")
    end

    assert_match(/could not list the Cabby releases.*pin a full version such as #{Cabby::Rails::SERVER_VERSION}/m,
                 error.message)
  end

  def test_the_repository_is_read_as_an_address_never_as_an_option
    repository = git_repository(%w[v0.5.8])
    marker = File.join(File.dirname(@dir, 2), "ran")
    system("git", "-C", repository, "remote", "add", "origin", repository, exception: true)

    Dir.chdir(repository) do
      assert_raises(Cabby::ServerBinary::Error) { Cabby::ServerBinary.git_tags("--upload-pack=touch #{marker};") }
    end

    refute_path_exists marker
  end

  def test_without_git_a_partial_version_says_to_pin_a_full_one
    path = ENV.fetch("PATH")
    ENV["PATH"] = File.dirname(@dir)
    error = assert_raises(Cabby::ServerBinary::Error) { Cabby::ServerBinary.git_tags("file:///nowhere") }

    assert_match(/git.*pin a full version/m, error.message)
  ensure
    ENV["PATH"] = path
  end

  def test_a_version_that_is_not_one
    assert_raises(Cabby::ServerBinary::Error) { binary("latest").path }
  end

  def test_the_targets_with_a_prebuilt_server
    {
      %w[arm64 darwin25] => "aarch64-apple-darwin",
      %w[aarch64 darwin23.4.0] => "aarch64-apple-darwin",
      %w[x86_64 linux] => "x86_64-unknown-linux-gnu",
      %w[x86_64 linux-gnu] => "x86_64-unknown-linux-gnu",
      %w[aarch64 linux] => "aarch64-unknown-linux-gnu"
    }.each do |platform, target|
      assert_equal target, Cabby::ServerBinary.new(@dir, "0.5.8", platform: platform).target, platform.inspect
    end
  end

  def test_a_platform_without_a_prebuilt_server_says_how_to_go_on
    [%w[x86_64 darwin23], %w[x86_64 linux-musl], %w[x64 mingw-ucrt], %w[riscv64 linux]].each do |platform|
      error = assert_raises(Cabby::ServerBinary::Error) { binary("0.5.8", platform: platform).path }

      assert_includes error.message, "no prebuilt Cabby server for #{platform.join("-")}"
      assert_includes error.message, "https://docs.cabbyhq.com/install"
      refute_path_exists @dir
    end
  end

  private

  def serve(versions, **)
    @releases = FakeReleases.new(versions, **)
  end

  def binary(version, platform: APPLE_SILICON)
    list_tags = lambda do |_repository|
      @listings += 1
      @releases.tags
    end
    Cabby::ServerBinary.new(@dir, version, platform: platform, list_tags: list_tags,
                                           releases_url: @releases&.url || "http://127.0.0.1:1")
  end

  # A git repository with one commit and these tags, in the test's directory.
  def git_repository(tags)
    repository = File.join(File.dirname(@dir), "releases")
    git = lambda do |*args|
      _, status = Open3.capture2e("git", "-C", repository, "-c", "user.name=Test", "-c", "user.email=test@test",
                                  *args)
      flunk "git #{args.join(" ")} failed" unless status.success?
    end
    FileUtils.mkdir_p(repository)
    git.call("init", "-q")
    git.call("commit", "-q", "--allow-empty", "-m", "releases")
    tags.each { |tag| git.call("tag", tag) }
    repository
  end
end
