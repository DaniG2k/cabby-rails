module Cabby
  module Rails
    # A channel or connection instance lasts one RPC call; the server keeps declared values
    # between calls (`istate` for a channel, `cstate` for the connection).
    module State
      extend ActiveSupport::Concern

      class_methods do
        def state_attr_accessor(*names)
          names.each do |name|
            key = name.to_s
            define_method(name) { cabby_state.read(key) }
            define_method(:"#{name}=") { |value| cabby_state.write(key, value) }
          end
        end
      end

      def cabby_state
        @cabby_state ||= Store.new
      end

      def cabby_state=(store)
        @cabby_state = store
      end

      # Values as the server holds them: a JSON string per key, "" for none.
      class Store
        def initialize(encoded = {})
          @encoded = encoded.is_a?(Hash) ? encoded.to_h { |k, v| [k.to_s, v.to_s] } : {}
          @values = {}
          @read_as = {}
          @raw = {}
        end

        def read(key)
          return @values[key] if @values.key?(key)

          value = decode(@encoded[key])
          # Kept so a value changed in place is noticed.
          @read_as[key] = encode(value)
          @values[key] = value
        end

        def write(key, value)
          @read_as.delete(key)
          @values[key] = value
        end

        # A key the server reads itself, such as a channel's whisper stream: a plain string,
        # not JSON; "" for none.
        def read_raw(key) = @raw.fetch(key) { @encoded.fetch(key, "") }

        def write_raw(key, value)
          @raw[key] = value.to_s
        end

        # Only what differs from what the server sent, so unrelated keys are left alone.
        def changes
          changed = @values.each_with_object({}) do |(key, value), result|
            encoded = encode(value)
            result[key] = encoded unless encoded == @read_as.fetch(key) { @encoded.fetch(key, "") }
          end
          changed.merge(@raw.reject { |key, value| value == @encoded.fetch(key, "") })
        end

        private

        def encode(value) = value.nil? ? "" : Serializer.generate(value)

        def decode(raw)
          return if raw.nil? || raw.empty?

          Serializer.load(JSON.parse(raw))
        rescue JSON::ParserError
          raw
        end
      end
    end
  end
end
