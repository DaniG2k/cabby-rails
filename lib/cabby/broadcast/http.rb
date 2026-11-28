require "net/http"
require "openssl"
require "uri"

module Cabby
  module Broadcast
    # POSTs to the server's broadcast endpoint over a few kept-alive connections.
    class HTTP
      # A kept-alive connection the server closed: worth one more try on a fresh one.
      STALE = [EOFError, IOError, Errno::ECONNRESET, Errno::EPIPE, Errno::ECONNABORTED].freeze
      TIMEOUTS = [Net::OpenTimeout, Net::ReadTimeout, Net::WriteTimeout].freeze
      MAX_IDLE = 4
      EXCERPT = 200

      attr_reader :url

      def self.from_config(config)
        new(url: config.broadcast_url, key: config.broadcast_bearer,
            open_timeout: config.broadcast_open_timeout, read_timeout: config.broadcast_read_timeout)
      end

      def initialize(url:, key:, open_timeout:, read_timeout:)
        @url = URI(url)
        @key = key
        @open_timeout = open_timeout
        @read_timeout = read_timeout
        @idle = []
        @lock = Mutex.new
      end

      def broadcast(json)
        check(post(json))
      end

      def shutdown
        connections = @lock.synchronize { @idle.slice!(0..) }
        connections.each { |http| finish(http) }
      end

      private

      def post(json, attempt: 1)
        http = checkout
        response = http.request(request(json))
        checkin(http)
        response
      rescue *TIMEOUTS => e
        finish(http)
        raise BroadcastError, "Cabby broadcast to #{shown_url} timed out (#{e.class})"
      rescue *STALE => e
        finish(http)
        return post(json, attempt: attempt + 1) if attempt == 1

        raise BroadcastError, "Cabby broadcast to #{shown_url} failed: the connection closed (#{e.class})"
      rescue SystemCallError, SocketError, OpenSSL::SSL::SSLError => e
        finish(http)
        raise BroadcastError, "Cabby broadcast to #{shown_url} failed: #{e.message}"
      end

      def request(json)
        headers = { "Content-Type" => "application/json" }
        headers["Authorization"] = "Bearer #{@key}" if @key
        Net::HTTP::Post.new(@url.request_uri, headers).tap { |r| r.body = json }
      end

      def check(response)
        return if response.code.start_with?("2")

        body = response.body.to_s.strip
        body = "#{body[0, EXCERPT]}..." if body.size > EXCERPT
        raise BroadcastError.new("Cabby refused the broadcast: HTTP #{response.code}: #{body}",
                                 status: response.code.to_i)
      end

      def checkout
        @lock.synchronize { @idle.pop } || connect
      end

      def checkin(http)
        keep = @lock.synchronize { @idle.size < MAX_IDLE && @idle.push(http) }
        finish(http) unless keep
      end

      def connect
        http = Net::HTTP.new(@url.host, @url.port)
        http.use_ssl = @url.scheme == "https"
        http.open_timeout = @open_timeout
        http.read_timeout = @read_timeout
        http.write_timeout = @read_timeout
        http.start
      end

      def finish(http)
        http&.finish if http&.started?
      rescue IOError
        nil
      end

      # Error messages name the endpoint without any credentials.
      def shown_url = "#{@url.scheme}://#{@url.host}:#{@url.port}#{@url.path}"
    end
  end
end
