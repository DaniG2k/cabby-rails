module RuboCop
  module Cop
    module Cabby
      # The calls a channel answers, each one RPC call on a new instance: subscribe (`subscribed`
      # and its callbacks), unsubscribe (likewise) and each public method, an action. A call runs
      # the channel's own methods it reaches, and `initialize`. Methods no call reaches (a
      # `rescue_from` handler, a timer) are left out, so what they do is not judged. Subscribe is
      # a subscription's first call and unsubscribe its last: what subscribe reads, and what
      # unsubscribe sets, is the same without Cabby.
      class ChannelCalls
        RULES = ::Cabby::Rails::Compatibility
        CALLBACKS = {
          RULES::FIRST_CALL => %i[before_subscribe after_subscribe on_subscribe],
          RULES::LAST_CALL => %i[before_unsubscribe after_unsubscribe on_unsubscribe]
        }.freeze
        ATTRIBUTES = { attr_reader: %i[reader], attr_writer: %i[writer], attr_accessor: %i[reader writer] }.freeze
        VISIBILITIES = %i[public protected private].freeze

        def initialize(class_node)
          @methods = {}
          @actions = []
          @attributes = { reader: Set.new, writer: Set.new }
          @callbacks = CALLBACKS.transform_values { [] }
          @units = {}
          body = class_node.body
          nodes = body&.begin_type? ? body.children : [body].compact
          nodes.reduce(:public) { |visibility, node| scan(node, visibility) }
        end

        # Each value a call sets and a later call reads without setting it: yields where it is
        # set, the instance variable and the call that reads it, once per place.
        def each_lost_value
          reported = Set.new
          reaches = calls.transform_values { |nodes| reach(nodes) }
          setting = reaches.select { |call, _| RULES.sets_for_later_calls?(call) }.values.reduce(Set.new, :|)
          reaches.select { |call, _| RULES.reads_earlier_calls?(call) }.each do |call, reached|
            lost = lost_in(reached)
            (setting - reached).flat_map(&:writes).each do |write|
              next unless lost.include?(write.name) && reported.add?(write.location)

              yield write.location, write.name, call
            end
          end
        end

        private

        def calls
          subscriptions = CALLBACKS.keys.to_h { |name| [name, [@methods[name], *@callbacks[name]]] }
          actions = @actions.to_h { |name| [name, [@methods[name]]] }
          subscriptions.merge(actions).transform_values(&:compact).reject { |_call, nodes| nodes.empty? }
                       .transform_values { |nodes| [*nodes, @methods[:initialize]].compact }
        end

        # What the call reads and does not set afresh.
        def lost_in(reached)
          reached.flat_map(&:reads).to_set - reached.flat_map(&:writes).select(&:fresh).map(&:name)
        end

        # Reads the class body in order; returns the visibility for what follows.
        def scan(node, visibility)
          case node.type
          when :def then define(node, visibility)
          when :block, :numblock then callback(node.send_node)&.push(node.body)
          when :send then return declare(node, visibility)
          end
          visibility
        end

        def define(node, visibility)
          name = node.method_name
          @methods[name] = node
          @actions << name if visibility == :public && !CALLBACKS.key?(name) && name != :initialize
        end

        def declare(node, visibility)
          return visibility unless node.receiver.nil?

          name = node.method_name
          if VISIBILITIES.include?(name)
            return name if node.arguments.empty?

            node.arguments.each { |argument| change_visibility(argument, name) }
          elsif ATTRIBUTES.key?(name)
            ATTRIBUTES[name].each { |kind| @attributes[kind].merge(symbols(node)) }
          else
            callback(node)&.concat(symbols(node))
          end
          visibility
        end

        # `private def x`, `private attr_reader :x` and `private :x`.
        def change_visibility(argument, visibility)
          case argument.type
          when :def then define(argument, visibility)
          when :send then declare(argument, visibility)
          when :sym then @actions.delete(argument.value) unless visibility == :public
          end
        end

        def symbols(node) = node.arguments.select(&:sym_type?).map(&:value)

        # The list of callbacks a `before_subscribe` (and the like) adds to, or nil.
        def callback(send_node)
          return unless send_node.receiver.nil?

          call, = CALLBACKS.find { |_call, names| names.include?(send_node.method_name) }
          @callbacks[call] if call
        end

        # The units a call runs: its own, and the channel's methods they call.
        def reach(nodes)
          reached = Set.new
          queue = nodes.map { |node| node.is_a?(Symbol) ? @methods[node] : node }.compact
          while (node = queue.shift)
            unit = @units[node] ||= Unit.new(node, @attributes)
            queue.concat(unit.calls.filter_map { |name| @methods[name] }) if reached.add?(unit)
          end
          reached
        end

        # A method or a callback's block, and what it does with instance variables: `@a = x`,
        # `@a ||= x` and an attribute writer set `@a` afresh; `@a += 1` and `@a &&= x` need the
        # value already there.
        class Unit
          include ChannelClass

          UPDATES = %i[op_asgn and_asgn].freeze

          Write = Struct.new(:name, :location, :fresh)

          def initialize(node, attributes)
            @node = node
            @attributes = attributes
          end

          def calls = own_calls.map(&:method_name)

          def writes
            @writes ||= of_type(:ivasgn).map { |n| Write.new(n.name, n.loc.name, !UPDATES.include?(n.parent&.type)) } +
                        attribute_calls(:writer).map { |send| Write.new(ivar(send), send, true) }
          end

          def reads
            @reads ||= of_type(:ivar).map(&:name) + writes.reject(&:fresh).map(&:name) +
                       attribute_calls(:reader).map { |send| ivar(send) }
          end

          private

          def of_type(type) = [@node, *@node.each_descendant(type)].select { |n| n.type == type }

          def own_calls = @own_calls ||= of_type(:send).select { |send| own_call?(send) }

          # `self.a = x` for an attribute writer, `a` for a reader.
          def attribute_calls(kind)
            own_calls.select do |send|
              shape = kind == :writer ? send.setter_method? : !send.arguments?
              shape && @attributes[kind].include?(attribute(send))
            end
          end

          def attribute(send) = send.method_name.to_s.delete_suffix("=").to_sym

          def ivar(send) = :"@#{attribute(send)}"
        end
      end
    end
  end
end
