require "concurrent/map"
require "concurrent/set"

module Cabby
  module Rails
    module Compatibility
      # Instance variables across a channel's calls (subscribe, each action, unsubscribe). On
      # Cabby each call has a new instance, so a value the app sets in one call is gone in the
      # next. Around each call this notes what the app's code sets; a channel kept for several
      # calls (as in a channel test) loses those values, as it would on Cabby; and a call whose
      # methods read a value an earlier call set, without setting it themselves, raises. As in
      # the cop, subscribe's reads are not checked and unsubscribe's values are not noted: no
      # call of the subscription runs before the one or after the other.
      #
      # Reads are found in the bytecode of the channel's methods the call ran. Callback blocks
      # are not methods: what they set is noted, what they read is not checked.
      module InstanceVariables
        # Per channel class (by name, so a reloaded class keeps it): what the app's calls set.
        SET = Concurrent::Map.new
        BYTECODE = Concurrent::Map.new

        module_function

        # `call` is FIRST_CALL, LAST_CALL or another name, for an action.
        def check(channel, call, &)
          earlier = SET.compute_if_absent(channel.class.name) { Concurrent::Set.new }
          earlier.each { |name| channel.remove_instance_variable(name) if channel.instance_variable_defined?(name) }
          watch(channel, call, earlier, &)
        end

        def watch(channel, call, earlier, &)
          before = channel.instance_variables
          ran = []
          trace = TracePoint.new(:call) do |tp|
            method = tp.self.equal?(channel) && method_called(tp.defined_class, tp.method_id)
            ran << method if method
          end
          trace.enable(target_thread: Thread.current, &)
        ensure
          earlier.merge(channel.instance_variables - before - framework) if Compatibility.sets_for_later_calls?(call)
          method, name = lost_value(channel, ran, earlier) if Compatibility.reads_earlier_calls?(call)
          if name
            raise CompatibilityError, "#{channel.class.name}##{method.name} reads #{name}, " \
                                      "which an earlier call set: #{STATE_HINT}"
          end
        end

        # The hook runs inside the app's call, where an error would surface as the app's own: a
        # method that cannot be looked up (removed meanwhile, say) is skipped instead.
        def method_called(owner, name)
          owner.instance_method(name)
        rescue StandardError
          nil
        end

        # The first value a method of the call reads that an earlier call set and this one did not.
        def lost_value(channel, ran, earlier)
          set_now = ran.flat_map { |method| variables(method, :setinstancevariable) }
          ran.each do |method|
            name = variables(method, :getinstancevariable).find do |read|
              earlier.include?(read) && !set_now.include?(read) && !channel.instance_variable_defined?(read)
            end
            return method, name if name
          end
          nil
        end

        # The instance variables a method's bytecode reads or sets.
        def variables(method, instruction)
          BYTECODE.compute_if_absent([method, instruction]) do
            iseq = defined?(RubyVM::InstructionSequence) && RubyVM::InstructionSequence.of(method)
            iseq ? iseq.to_a.flatten.each_cons(2).filter_map { |op, name| name if op == instruction }.uniq : []
          end
        end

        # What Action Cable and the gem set on a channel themselves.
        def framework
          @framework ||= ::ActionCable::Channel::Base.ancestors.flat_map do |mod|
            (mod.instance_methods(false) + mod.private_instance_methods(false)).flat_map do |name|
              variables(mod.instance_method(name), :setinstancevariable)
            end
          end.uniq
        end
      end
    end
  end
end
