# Counts the RPC calls the app received, by kind, through the endpoint's instrumentation.
class RpcCalls
  def initialize
    @calls = Queue.new
    @subscriber = ActiveSupport::Notifications.subscribe("rpc.cabby") { |*, payload| @calls << payload[:call] }
  end

  def all
    list = []
    list << @calls.pop until @calls.empty?
    (@seen ||= []).concat(list)
  end

  def count(call) = all.count(call)

  def stop = ActiveSupport::Notifications.unsubscribe(@subscriber)
end
