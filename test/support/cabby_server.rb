require "net/http"
require "support/child_process"

# A real cabby binary on free ports.
class CabbyServer < ChildProcess
  DEFAULT_BIN = File.expand_path("../../../cabby-bin/cabby-0.5.3", __dir__)

  class << self
    def bin
      path = ENV.fetch("CABBY_BIN", DEFAULT_BIN)
      path if File.executable?(path)
    end

    def skip_message
      "no cabby binary: set CABBY_BIN to a compiled cabby (looked at #{ENV.fetch("CABBY_BIN", DEFAULT_BIN)})"
    end
  end

  attr_reader :broadcast_port

  # `separate_broadcast_port: true` serves broadcasts on a port of their own.
  def initialize(*args, separate_broadcast_port: false)
    super()
    @args = args
    @separate_broadcast_port = separate_broadcast_port
  end

  def ws_url(path = "/cable") = "ws://127.0.0.1:#{port}#{path}"

  def http_url(path) = "http://127.0.0.1:#{port}#{path}"

  def broadcast_url = "http://127.0.0.1:#{broadcast_port || port}/_broadcast"

  private

  def command
    @broadcast_port = ChildProcess.free_port if @separate_broadcast_port
    extra = @broadcast_port ? ["--http_broadcast_port=#{@broadcast_port}"] : []
    [self.class.bin, "--port=#{port}", "--host=127.0.0.1", "--ignore-config-path", "--presets=none", *extra, *@args]
  end

  def ready?
    Net::HTTP.get_response(URI(http_url("/health"))).code == "200"
  rescue SystemCallError, IOError, Net::ReadTimeout
    false
  end
end
