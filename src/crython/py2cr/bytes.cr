class Crython::PyObject
  # Copy the contents of Python bytes to a writable Crystal Bytes slice.
  def to_bytes : Bytes
    Crython.with_gil do
      if LibCrythonRuntime.bytes_check(@raw) == 0
        raise TypeError.new(get_type_name, "Bytes", "Expected Python bytes")
      end

      if LibPython.bytes_as_string_and_size(@raw, out data, out length) != 0
        error = Crython.capture_python_error
        raise ValueError.new("Failed to read Python bytes: #{error}", error)
      end
      if length > Int32::MAX
        raise ValueError.new("Python bytes length #{length} exceeds the maximum Crystal Bytes length")
      end

      Bytes.new(data.as(UInt8*), length, read_only: true).dup
    end
  end
end
