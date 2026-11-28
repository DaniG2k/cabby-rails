module Cabby
  module Rails
    # The server keeps the identifiers string a connection answered and matches it byte for byte
    # (remote disconnects send the same string), so it must be the same for the same identifiers
    # whatever order they were declared or assigned in.
    module Identifiers
      module_function

      def dump(connection)
        encode(connection.identifiers.to_h { |name| [name, connection.public_send(name)] })
      end

      def encode(values)
        Serializer.generate(values.compact)
      end

      def restore(connection, string)
        names = connection.identifiers.map(&:to_s)
        parse(string).each do |name, value|
          next unless names.include?(name)

          if Serializer.record?(value)
            restore_lazily(connection, name, value[Serializer::GLOBAL_ID_KEY])
          else
            connection.public_send(:"#{name}=", Serializer.load(value))
          end
        end
      end

      def parse(string)
        values = JSON.parse(string.to_s)
        values.is_a?(Hash) ? values : {}
      rescue JSON::ParserError
        {}
      end

      # Commands that never read a record should not pay for loading it.
      def restore_lazily(connection, name, global_id)
        ivar = :"@#{name}"
        connection.define_singleton_method(name) do
          instance_variable_set(ivar, Serializer.locate(global_id)) unless instance_variable_defined?(ivar)
          instance_variable_get(ivar)
        end
      end
    end
  end
end
