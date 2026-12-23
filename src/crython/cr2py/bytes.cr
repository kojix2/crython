struct Slice(T)
  # Copy Crystal Bytes to a Python bytes object.
  def to_py : Crython::PyObject
    {% unless T == UInt8 %}
      {% raise "Only Slice(UInt8) can be converted to Python bytes" %}
    {% end %}

    Crython.with_gil do
      result = Crython::LibPython.bytes_from_string_and_size(to_unsafe.as(LibC::Char*), size)
      if result.null?
        error = Crython.capture_python_error
        raise Crython::ValueError.new("Failed to create Python bytes: #{error}", error)
      end
      Crython::PyObject.from_owned(result)
    end
  end

  # Copy a Python bytes object to Crystal Bytes.
  def self.new(pyobject : Crython::PyObject) : self
    {% unless T == UInt8 %}
      {% raise "Python bytes can only be converted to Slice(UInt8)" %}
    {% end %}

    pyobject.to_bytes
  end
end
