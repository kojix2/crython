require "spec"
require "complex"
require "../src/crython"
require "../src/crython/*"

{% if Fiber::ExecutionContext::Isolated.resolve? %}
  # Keep the process-wide Python runtime and its callers on the same OS thread.
  examples = Channel(Spec::Example::Procsy).new
  results = Channel(Exception?).new
  python_thread = Fiber::ExecutionContext::Isolated.new("Crython specs") do
    while example = examples.receive?
      error = begin
        example.run
        nil
      rescue ex
        ex
      end
      results.send(error)
    end
  end

  Spec.around_each do |example|
    examples.send(example)
    results.receive.try { |error| raise error }
  end

  Spec.after_suite do
    examples.close
    python_thread.wait
  end
{% end %}

def with_crython(&) : Nil
  Crython.init
  yield
end
