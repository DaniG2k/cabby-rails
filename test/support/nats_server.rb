require "support/child_process"

# A throwaway nats-server.
class NatsServer < ChildProcess
  DEFAULT_BIN = File.expand_path("../../../cabby/target/test-services/nats-server", __dir__)

  def self.bin
    path = ENV.fetch("NATS_SERVER_BIN", DEFAULT_BIN)
    path if File.executable?(path)
  end

  def self.skip_message = "no nats-server: set NATS_SERVER_BIN (looked at #{ENV.fetch("NATS_SERVER_BIN", DEFAULT_BIN)})"

  def url = "nats://127.0.0.1:#{port}"

  private

  def command = [self.class.bin, "-a", "127.0.0.1", "-p", port.to_s]

  def ready? = port_open?
end
