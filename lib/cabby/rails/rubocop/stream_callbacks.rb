module RuboCop
  module Cop
    module Cabby
      # Checks for `stream_from` and `stream_for` with a callback (a block, a second argument)
      # or a coder other than ActiveSupport::JSON: Cabby sends broadcasts to the clients itself,
      # so neither is applied. A coder held in a variable is not known here and not flagged.
      #
      # @example
      #   # bad
      #   stream_from("chat") { |message| transmit(message.merge(seen: true)) }
      #   stream_for room, coder: MessagePackCoder
      #
      #   # good: broadcast what the clients should receive
      #   stream_from "chat"
      #   stream_for room, coder: ActiveSupport::JSON
      class StreamCallbacks < Base
        include ChannelClass

        CALLBACK = ::Cabby::Rails::Compatibility::STREAM_CALLBACK
        CODER = ::Cabby::Rails::Compatibility::STREAM_CODER
        RESTRICT_ON_SEND = %i[stream_from stream_for].freeze

        # @!method coder(node)
        def_node_matcher :coder, "(hash <$(pair (sym :coder) _) ...>)"

        # @!method default_coder?(node)
        def_node_matcher :default_coder?, "(const (const {nil? cbase} :ActiveSupport) :JSON)"

        def on_send(node)
          return unless own_call?(node) && in_channel?(node)

          _stream, callback, = node.arguments.reject(&:hash_type?)
          add_offense(callback, message: CALLBACK) if callback && !callback.nil_type?
          add_offense(node, message: CALLBACK) if node.block_literal?
          check_coder(node.last_argument)
        end

        private

        def check_coder(options)
          pair = options && coder(options)
          return unless pair&.value&.const_type?

          add_offense(pair, message: CODER) unless default_coder?(pair.value)
        end
      end
    end
  end
end
