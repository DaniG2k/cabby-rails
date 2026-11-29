require "json"
require "socket"
require "uri"
require "websocket/driver"

# A small Action Cable client over a plain TCP socket, for tests.
class WsClient
  TIMEOUT = 5

  attr_reader :url

  def initialize(url, headers: {}, protocol: "actioncable-v1-json")
    @url = url
    uri = URI(url)
    @socket = TCPSocket.new(uri.host, uri.port)
    @driver = WebSocket::Driver.client(self, protocols: [protocol])
    headers.each { |name, value| @driver.set_header(name, value) }
    @messages = Queue.new
    @closed = false
    @driver.on(:message) { |event| @messages << JSON.parse(event.data) }
    @driver.on(:close) { @closed = true }
    @driver.start
    @reader = Thread.new { read_loop }
  end

  def write(data)
    @socket.write(data)
  rescue IOError, SystemCallError
    @closed = true
  end

  def send_command(command, identifier, data = nil)
    message = { command: command, identifier: identifier }
    message[:data] = data.to_json if data
    @driver.text(message.to_json)
  end

  def subscribe(identifier) = send_command("subscribe", identifier)

  def perform(identifier, action, data = {}) = send_command("message", identifier, data.merge(action: action))

  # The next message that is not a ping, or nil after the timeout.
  def receive(timeout: TIMEOUT)
    deadline = monotonic + timeout
    loop do
      remaining = deadline - monotonic
      return nil if remaining <= 0

      message = @messages.pop(timeout: remaining)
      return nil if message.nil?
      return message unless message["type"] == "ping"
    end
  end

  # Every non-ping message that arrives within the window.
  def drain(window: 0.5)
    messages = []
    while (message = receive(timeout: window))
      messages << message
    end
    messages
  end

  def closed?(timeout: TIMEOUT)
    deadline = monotonic + timeout
    sleep 0.02 until @closed || monotonic > deadline
    @closed
  end

  def close
    @driver.close
    @reader.join(1)
  ensure
    @socket.close unless @socket.closed?
  end

  private

  def read_loop
    loop do
      data = @socket.readpartial(16_384)
      @driver.parse(data)
    end
  rescue IOError, SystemCallError
    @closed = true
  end

  def monotonic
    Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end
end
