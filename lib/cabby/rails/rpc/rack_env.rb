require "stringio"
require "uri"

module Cabby
  module Rails
    class RPC
      # The Rack env of the client's WebSocket request, rebuilt from the url and headers the
      # server forwards, so cookies, the session, headers and params read as they would in
      # Action Cable.
      module RackEnv
        # Upgrade headers would make Action Cable set up a real WebSocket.
        SKIPPED_HEADERS = %w[connection upgrade].freeze

        module_function

        def build(url, headers)
          uri = parse_url(url)
          env = ::Rails.application.env_config.merge(url_env(uri))
          headers.each do |name, value|
            next if SKIPPED_HEADERS.include?(name.to_s.downcase)

            env[rack_key(name.to_s)] = value.to_s
          end
          env
        end

        # Runs the block inside the app's session middleware, so `request.session` and
        # `cookies` behave as in a normal request.
        def with_session(env, &block)
          store = ::Rails.application.config.session_store
          return yield unless store

          result = nil
          app = lambda do |_env|
            result = block.call
            [200, {}, []]
          end
          store.new(app, ::Rails.application.config.session_options).call(env)
          result
        end

        def url_env(uri)
          https = %w[wss https].include?(uri.scheme)
          host = uri.host || "localhost"
          default_port = https ? 443 : 80
          port = uri.port || default_port
          {
            "REQUEST_METHOD" => "GET", "SCRIPT_NAME" => "", "PATH_INFO" => uri.path.to_s.empty? ? "/" : uri.path,
            "QUERY_STRING" => uri.query.to_s, "SERVER_NAME" => host, "SERVER_PORT" => port.to_s,
            "SERVER_PROTOCOL" => "HTTP/1.1", "HTTP_HOST" => port == default_port ? host : "#{host}:#{port}",
            "HTTPS" => https ? "on" : "off", "rack.url_scheme" => https ? "https" : "http",
            "rack.input" => StringIO.new(+""), "rack.errors" => $stderr
          }
        end

        def parse_url(url)
          URI.parse(url.to_s)
        rescue URI::InvalidURIError
          URI.parse("")
        end

        def rack_key(name)
          case name.downcase
          when "remote_addr" then "REMOTE_ADDR"
          when "content-type" then "CONTENT_TYPE"
          when "content-length" then "CONTENT_LENGTH"
          else "HTTP_#{name.upcase.tr("-", "_")}"
          end
        end
      end
    end
  end
end
