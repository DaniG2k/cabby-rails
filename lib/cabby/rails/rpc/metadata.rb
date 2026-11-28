module Cabby
  module Rails
    class RPC
      # Metadata pairs arrive as headers; x-cabby-meta-<key> is preferred, and the server sends
      # x-anycable-meta-<key>.
      class Metadata
        PREFIXES = %w[HTTP_X_CABBY_META_ HTTP_X_ANYCABLE_META_].freeze

        def initialize(env)
          @env = env
        end

        def [](key)
          name = key.to_s.upcase.tr("-", "_")
          PREFIXES.each do |prefix|
            value = @env["#{prefix}#{name}"].to_s
            return value unless value.empty?
          end
          nil
        end

        def sid = self["sid"]
      end
    end
  end
end
