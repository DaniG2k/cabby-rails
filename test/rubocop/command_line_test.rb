require "test_helper"
require "open3"
require "tmpdir"

# The cops as an app runs them: `-r cabby/rails/rubocop --only Cabby`, or `require:` in its
# .rubocop.yml.
class RubocopCommandLineTest < Minitest::Test
  CHANNEL = <<~RUBY.freeze
    class TickerChannel < ApplicationCable::Channel
      periodically :tick, every: 1

      def subscribed
        @room = params[:room]
        stream_from("ticker") { |message| transmit(message) }
      end

      def speak = transmit({ room: @room })
    end
  RUBY
  ALL_COPS = "AllCops:\n  TargetRubyVersion: 3.2\n  NewCops: enable\n  SuggestExtensions: false\n".freeze

  def setup
    @dir = Dir.mktmpdir("cabby-rubocop")
    File.write(File.join(@dir, "ticker_channel.rb"), CHANNEL)
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def test_required_on_the_command_line
    config(ALL_COPS)

    assert_equal %w[Cabby/InstanceVariables Cabby/PeriodicTimers Cabby/StreamCallbacks],
                 cops_flagged("-r", "cabby/rails/rubocop", "--only", "Cabby")
  end

  def test_required_in_the_configuration
    config("require:\n  - cabby/rails/rubocop\n#{ALL_COPS}")

    assert_includes cops_flagged, "Cabby/PeriodicTimers"
  end

  private

  def config(text) = File.write(File.join(@dir, ".rubocop.yml"), text)

  def cops_flagged(*)
    out, status = Open3.capture2e(RbConfig.ruby, Gem.bin_path("rubocop", "rubocop"), "--format", "emacs", *,
                                  "ticker_channel.rb", chdir: @dir)

    refute_predicate status, :success?, out
    out.scan(%r{ (Cabby/\w+):}).flatten.uniq.sort
  end
end
