require "support/child_process"

# A throwaway redis-server: no persistence, nothing written outside a temporary directory.
class RedisServer < ChildProcess
  DEFAULT_BIN = "/opt/homebrew/bin/redis-server".freeze

  def self.bin
    path = ENV.fetch("REDIS_SERVER_BIN", DEFAULT_BIN)
    path if File.executable?(path)
  end

  def self.skip_message
    "no redis-server: set REDIS_SERVER_BIN (looked at #{ENV.fetch("REDIS_SERVER_BIN", DEFAULT_BIN)})"
  end

  def url = "redis://127.0.0.1:#{port}"

  def stop
    super
    FileUtils.rm_rf(@dir) if @dir
  end

  private

  def command
    @dir ||= Dir.mktmpdir("cabby-redis")
    [self.class.bin, "--port", port.to_s, "--bind", "127.0.0.1", "--save", "", "--appendonly", "no",
     "--dir", @dir]
  end

  def ready? = port_open?
end
