require "support/child_process"

# A throwaway redis-server: no persistence, nothing written outside a temporary directory.
class RedisServer < ChildProcess
  def self.bin = executable("REDIS_SERVER_BIN", "redis-server")

  def self.skip_message = missing("REDIS_SERVER_BIN", "redis-server")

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
