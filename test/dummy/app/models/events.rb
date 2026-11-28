# What the app's callbacks did, in order, for tests to wait on and check.
module Events
  @events = []
  @lock = Monitor.new
  @changed = @lock.new_cond

  class << self
    def record(name, **data)
      @lock.synchronize do
        @events << data.merge(event: name.to_s)
        @changed.broadcast
      end
    end

    def all = @lock.synchronize { @events.dup }

    def clear = @lock.synchronize { @events.clear }

    def named(name) = all.select { |e| e[:event] == name.to_s }

    def wait_for(name, timeout: 5)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
      @lock.synchronize do
        loop do
          found = @events.find { |e| e[:event] == name.to_s }
          return found if found

          remaining = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
          return nil if remaining <= 0

          @changed.wait(remaining)
        end
      end
    end
  end
end
