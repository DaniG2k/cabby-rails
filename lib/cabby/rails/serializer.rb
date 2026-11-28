require "json"

module Cabby
  module Rails
    # One JSON form for identifiers and state: hash keys sorted, so equal values always encode
    # to the same bytes, and records as a one-key object `{"_cabby_gid": "gid://..."}`. Only
    # that tag is looked up: a string, whoever sent it, always reads back as a string.
    module Serializer
      GLOBAL_ID_KEY = "_cabby_gid".freeze

      module_function

      def generate(value) = JSON.generate(dump(value))

      def dump(value)
        case value
        when Hash then dump_hash(value)
        when Array then value.map { |v| dump(v) }
        when String, Integer, Float, true, false, nil then value
        else dump_object(value)
        end
      end

      def load(value)
        return locate(value[GLOBAL_ID_KEY]) if record?(value)

        case value
        when Array then value.map { |v| load(v) }
        when Hash then value.transform_values { |v| load(v) }
        else value
        end
      end

      def record?(value)
        value.is_a?(Hash) && value.size == 1 && value[GLOBAL_ID_KEY].is_a?(String)
      end

      def locate(global_id) = GlobalID::Locator.locate(global_id)

      # The tag must only ever come from a record, so a hash may not carry it.
      def dump_hash(hash)
        hash.map do |key, v|
          key = key.to_s
          raise ArgumentError, "#{GLOBAL_ID_KEY} is a reserved key: it marks a record" if key == GLOBAL_ID_KEY

          [key, dump(v)]
        end.sort_by(&:first).to_h
      end

      def dump_object(value)
        return { GLOBAL_ID_KEY => value.to_global_id.to_s } if value.respond_to?(:to_global_id)

        json = value.as_json
        json.equal?(value) ? value.to_s : dump(json)
      end
    end
  end
end
