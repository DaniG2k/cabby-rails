require "socket"

# An HTTP server that records the RPC requests Cabby sends and refuses every connection, so a
# test can see the exact headers on the wire.
class CaptureRpc
  Request = Struct.new(:path, :headers, :body)

  attr_reader :port

  def initialize
    @server = TCPServer.new("127.0.0.1", 0)
    @port = @server.addr[1]
    @requests = Queue.new
    @thread = Thread.new { serve }
  end

  def url = "http://127.0.0.1:#{port}"

  def next_request(timeout: 5) = @requests.pop(timeout: timeout)

  def stop
    @server.close
    @thread.join(1)
  end

  private

  def serve
    loop do
      client = @server.accept
      handle(client)
    ensure
      client&.close
    end
  rescue IOError, SystemCallError
    nil
  end

  def handle(client)
    request_line = client.gets or return
    headers = {}
    while (line = client.gets) && line != "\r\n"
      name, value = line.split(":", 2)
      headers[name.downcase] = value.strip
    end
    body = client.read(headers.fetch("content-length", "0").to_i)
    @requests << Request.new(request_line.split[1], headers, body)

    answer = '{"status":2,"transmissions":["{\"type\":\"disconnect\"}"]}'
    client.write("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\n" \
                 "Content-Length: #{answer.bytesize}\r\nConnection: close\r\n\r\n#{answer}")
  end
end
