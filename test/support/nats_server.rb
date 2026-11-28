require "support/child_process"

# A throwaway nats-server.
class NatsServer < ChildProcess
  def self.bin = executable("NATS_SERVER_BIN", "nats-server")

  def self.skip_message = missing("NATS_SERVER_BIN", "nats-server")

  def url = "nats://127.0.0.1:#{port}"

  private

  def command = [self.class.bin, "-a", "127.0.0.1", "-p", port.to_s]

  def ready? = port_open?
end
