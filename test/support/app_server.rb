require "puma"
require "puma/log_writer"
require "puma/server"

# The dummy app served by Puma inside the test process, on a free port, so a test can see the
# app's callbacks directly.
class AppServer
  attr_reader :port

  def initialize(app = Rails.application)
    @server = Puma::Server.new(app, nil, min_threads: 1, max_threads: 8, log_writer: Puma::LogWriter.null)
    @server.add_tcp_listener("127.0.0.1", 0)
    @port = @server.connected_ports.first
  end

  def start
    @thread = @server.run
    self
  end

  def stop
    @server.stop(true)
  end

  def rpc_url = "http://127.0.0.1:#{port}/_cabby"

  def url(path) = "http://127.0.0.1:#{port}#{path}"
end
