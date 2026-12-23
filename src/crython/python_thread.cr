require "deque"

module Crython
  # Runs all CPython operations on one OS thread for the lifetime of the process.
  private class PythonThread
    # Raw threads wait on a condition variable for their replies.
    private class ThreadReply(T)
      @mutex = Thread::Mutex.new
      @ready = Thread::ConditionVariable.new
      @reply : T? = nil

      def send(reply : T) : Nil
        @mutex.synchronize do
          @reply = reply
          @ready.signal
        end
      end

      def receive : T
        @mutex.synchronize do
          loop do
            reply = @reply
            break reply unless reply.nil?
            @ready.wait(@mutex)
          end
        end
      end
    end

    @thread = Atomic(Thread?).new(nil)
    @mutex = Thread::Mutex.new
    @ready = Thread::ConditionVariable.new
    @jobs = Deque(Proc(Nil)).new

    def initialize
      {% if flag?(:execution_context) || (compare_versions(Crystal::VERSION, "1.21.0") >= 0 && !flag?(:without_mt) && !flag?(:preview_mt)) %}
        Fiber::ExecutionContext::Isolated.new("Crython Python") { run }
      {% else %}
        Thread.new("Crython Python") { run }
      {% end %}
    end

    def call(&block : -> T) : T forall T
      # Conversions and error handling can reenter Crython on the worker.
      return block.call if @thread.get == Thread.current

      reply = begin
        {% if flag?(:execution_context) || (compare_versions(Crystal::VERSION, "1.21.0") >= 0 && !flag?(:without_mt) && !flag?(:preview_mt)) %}
          if Fiber::ExecutionContext.current?
            Channel(Proc(T)).new(1)
          else
            ThreadReply(Proc(T)).new
          end
        {% else %}
          ThreadReply(Proc(T)).new
        {% end %}
      end

      job = -> do
        result = begin
          value = block.call
          Proc(T).new { value }
        rescue error
          Proc(T).new { raise error }
        end
        reply.send(result)
      end
      @mutex.synchronize do
        @jobs.push(job)
        @ready.signal
      end
      reply.receive.call
    end

    private def run : Nil
      @thread.set(Thread.current)
      loop do
        job = @mutex.synchronize do
          while @jobs.empty?
            @ready.wait(@mutex)
          end
          @jobs.shift
        end
        job.call
      end
    end
  end
end
