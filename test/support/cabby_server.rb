require "net/http"
require "socket"
require "tempfile"

# Starts a real cabby binary on free ports for one test and stops it in every exit path.
class CabbyServer
  DEFAULT_BIN = File.expand_path("../../../cabby-bin/cabby-0.5.3", __dir__)
  BOOT_TIMEOUT = 15

  class << self
    def bin
      path = ENV.fetch("CABBY_BIN", DEFAULT_BIN)
      path if File.executable?(path)
    end

    def skip_message
      "no cabby binary: set CABBY_BIN to a compiled cabby (looked at #{ENV.fetch("CABBY_BIN", DEFAULT_BIN)})"
    end

    def free_port
      server = TCPServer.new("127.0.0.1", 0)
      server.addr[1]
    ensure
      server&.close
    end

    def running
      @running ||= []
    end
  end

  attr_reader :port, :log

  def initialize(*args)
    @args = args
  end

  def start
    3.times do
      @port = self.class.free_port
      @log = Tempfile.new(["cabby", ".log"])
      @pid = Process.spawn(cabby_env, self.class.bin, *command_args, out: @log.path, err: @log.path, pgroup: true,
                                                                     unsetenv_others: true)
      self.class.running << self
      return self if ready_in_time?

      stop
    end
    raise "cabby did not start:\n#{log_text}"
  end

  def stop
    return unless @pid

    pid = @pid
    @pid = nil
    self.class.running.delete(self)
    terminate(pid)
  end

  def ws_url(path = "/cable")
    "ws://127.0.0.1:#{port}#{path}"
  end

  def http_url(path)
    "http://127.0.0.1:#{port}#{path}"
  end

  def log_text
    File.exist?(@log.path) ? File.read(@log.path) : ""
  end

  private

  def command_args
    ["--port=#{port}", "--host=127.0.0.1", "--ignore-config-path", "--presets=none", *@args]
  end

  # The server reads settings from its environment: nothing from the developer's shell may leak in.
  def cabby_env
    ENV.slice("PATH", "HOME", "TMPDIR")
  end

  def ready_in_time?
    deadline = monotonic + BOOT_TIMEOUT
    while monotonic < deadline
      return false if exited?
      return true if healthy?

      sleep 0.05
    end
    false
  end

  def healthy?
    Net::HTTP.get_response(URI(http_url("/health"))).code == "200"
  rescue SystemCallError, IOError, Net::ReadTimeout
    false
  end

  def exited?
    Process.waitpid(@pid, Process::WNOHANG)
  rescue Errno::ECHILD
    true
  end

  def terminate(pid)
    Process.kill("TERM", -pid)
    deadline = monotonic + 5
    until Process.waitpid(pid, Process::WNOHANG)
      if monotonic > deadline
        Process.kill("KILL", -pid)
        Process.waitpid(pid)
        break
      end
      sleep 0.02
    end
  rescue Errno::ESRCH, Errno::ECHILD
    nil
  end

  def monotonic
    Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end
end

Minitest.after_run { CabbyServer.running.dup.each(&:stop) }
at_exit { CabbyServer.running.dup.each(&:stop) }
