require "big"
require "../../crython"

module Crython::Py2Cr
  def self.to_big_int(pyobject : PyObject) : BigInt
    hex = Crython.with_gil do
      if LibCrythonRuntime.long_check(pyobject.raw) == 0
        raise TypeError.new(pyobject.get_type_name, "BigInt", "Expected Python int")
      end

      integer_hex(pyobject, BigInt)
    end

    BigInt.new(hex, base: 0)
  end
end

class Crython::PyObject
  # Convert a Python int to a Crystal BigInt.
  def to_big_i : BigInt
    Crython::Py2Cr.to_big_int(self)
  end
end

struct BigInt
  # Convert a Python int to a Crystal BigInt.
  def self.new(pyobject : Crython::PyObject) : BigInt
    pyobject.to_big_i
  end

  # Convert this BigInt to a Python int without narrowing its value.
  def to_py : Crython::PyObject
    hex = to_s(16)
    Crython.with_gil do
      result = Crython::LibPython.long_from_string(hex, nil, 16)
      if result.null?
        error = Crython.capture_python_error
        raise Crython::ValueError.new("Failed to convert BigInt to Python int: #{error}", error)
      end
      Crython::PyObject.from_owned(result)
    end
  end
end
