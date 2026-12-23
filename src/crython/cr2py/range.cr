struct Range(B, E)
  # Convert a finite range of primitive integers to a Python range.
  def to_py : Crython::PyObject
    first = self.begin
    last = self.end
    unless first.is_a?(Int::Primitive) && last.is_a?(Int::Primitive)
      raise Crython::TypeError.new(self.class.to_s, "range", "Expected finite integer endpoints")
    end

    Crython.with_gil do
      start = first.to_py
      stop = last.to_py
      # Adjust the endpoint with Python integers to avoid overflowing Crystal's integer types.
      stop = stop + 1 unless excludes_end?
      result = Crython::LibCrythonRuntime.range_new(start.to_unsafe, stop.to_unsafe)
      if result.null?
        error = Crython.capture_python_error
        raise Crython::CallError.new("range", error.try(&.to_s), error)
      end
      Crython::PyObject.from_owned(result)
    end
  end
end
