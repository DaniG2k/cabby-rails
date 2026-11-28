module Cabby
  module Rails
    class RPC
      # Tags pushed on each logger of a broadcast rather than with `tagged { }`, whose block a
      # broadcast logger runs once per destination.
      module LogTags
        module_function

        def with(tags)
          return yield if tags.empty?

          loggers = targets(::Rails.logger).select { |logger| logger.respond_to?(:push_tags) }
          loggers.each { |logger| logger.push_tags(*tags) }
          begin
            yield
          ensure
            loggers.each { |logger| logger.pop_tags(tags.size) }
          end
        end

        def targets(logger)
          logger.respond_to?(:broadcasts) ? logger.broadcasts : [logger]
        end
      end
    end
  end
end
