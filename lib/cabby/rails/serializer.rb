require "json"

module Cabby
  module Rails
    # One JSON form for identifiers and state: records as GlobalID strings, hash keys sorted, so
    # equal values always encode to the same bytes.
    module Serializer
      GID_PREFIX = "gid://".freeze

      module_function

      def generate(value) = JSON.generate(dump(value))

      def dump(value)
        case value
        when Hash then value.map { |k, v| [k.to_s, dump(v)] }.sort_by(&:first).to_h
        when Array then value.map { |v| dump(v) }
        when String, Integer, Float, true, false, nil then value
        else dump_object(value)
        end
      end

      def load(value)
        case value
        when String then global_id?(value) ? locate(value) : value
        when Array then value.map { |v| load(v) }
        when Hash then value.transform_values { |v| load(v) }
        else value
        end
      end

      def global_id?(value) = value.start_with?(GID_PREFIX) && !GlobalID.parse(value).nil?

      def locate(value) = GlobalID::Locator.locate(value)

      def dump_object(value)
        return value.to_global_id.to_s if value.respond_to?(:to_global_id)

        json = value.as_json
        json.equal?(value) ? value.to_s : dump(json)
      end
    end
  end
end
