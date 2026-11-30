require "test_helper"
require "open3"
require "tmpdir"
require "cabby/server_binary"
require "generators/cabby/setup/setup_generator"
require "support/fake_releases"

# bin/cabby, as cabby:setup writes it, run as a program.
class BinstubTest < Minitest::Test
  TEMPLATE = File.join(Cabby::Generators::SetupGenerator.source_root, "bin/cabby")

  def setup
    skip "no prebuilt server for this platform" unless Cabby::ServerBinary.new("", "0.5.8").target

    @tmp = Dir.mktmpdir("cabby")
    @app = File.join(@tmp, "My Projects", "app") # a space in the path
    FileUtils.mkdir_p(File.join(@app, "bin"))
    @binstub = File.join(@app, "bin", "cabby")
    FileUtils.cp(TEMPLATE, @binstub)
    @releases = FakeReleases.new([Cabby::Rails::SERVER_VERSION])
  end

  def teardown
    @releases&.stop
    FileUtils.rm_rf(@tmp) if @tmp
  end

  def test_installs_the_server_then_becomes_it_with_every_argument
    out, err, pid = run_binstub("--port=8080", "two words", "")

    assert_includes err, "Installing Cabby #{Cabby::Rails::SERVER_VERSION}"
    assert_equal ["pid #{pid}", "arg --port=8080", "arg two words", "arg "], out.lines(chomp: true),
                 "the server replaces the binstub's process and gets every argument"
    assert File.executable?(File.join(@app, "bin", "dist", "cabby"))
  end

  def test_with_no_arguments_from_a_folder_with_a_space
    out, _, pid = run_binstub

    assert_equal ["pid #{pid}"], out.lines(chomp: true)
  end

  def test_runs_offline_once_installed
    run_binstub
    @releases.stop
    @releases = nil

    out, err, = run_binstub("--version")

    assert_equal "cabby #{Cabby::Rails::SERVER_VERSION} (fake)\n", out
    assert_empty err
  end

  def test_a_failed_install_says_why_and_exits
    @releases.stop
    @releases = nil

    out, err, _, status = run_binstub

    refute status.success?
    assert_empty out
    assert_match(%r{^bin/cabby: could not download}, err)
  end

  private

  # Runs bin/cabby from another directory; returns its output, error output, pid and status.
  def run_binstub(*args)
    env = { "CABBY_RELEASES_URL" => @releases&.url || "http://127.0.0.1:1",
            "BUNDLE_GEMFILE" => File.expand_path("../../Gemfile", __dir__) }
    Open3.popen3(env, [@binstub, @binstub], *args, chdir: Dir.tmpdir) do |stdin, stdout, stderr, thread|
      stdin.close
      [stdout.read, stderr.read, thread.pid, thread.value]
    end
  end
end
