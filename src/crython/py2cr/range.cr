class Crython::PyObject
  # Convert a Python range with step 1 to a Crystal range with Int64 endpoints.
  def to_range : Range(Int64, Int64)
    Crython.with_gil do
      if LibCrythonRuntime.range_check(@raw) == 0
        raise TypeError.new(get_type_name, "Range(Int64, Int64)", "Expected Python range")
      end
      unless (attr("step") == 1).to_bool
        raise ValueError.new("Python range step must be 1")
      end

      first = attr("start").to_i64
      stop = attr("stop")
      if (stop > Int64::MAX).to_bool
        # Int64::MAX + 1 fits as an inclusive endpoint after subtracting one.
        first..(stop - 1).to_i64
      else
        first...stop.to_i64
      end
    end
  end
end
