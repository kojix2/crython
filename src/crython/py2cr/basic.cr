module Crython
  # Module for converting Python objects to Crystal types
  module Py2Cr
    # Convert a Python object to a Crystal Int32
    def self.to_int32(pyobject : PyObject) : Int32
      to_signed_integer(pyobject, Int32, strict: true)
    end

    # Convert a Python object to a Crystal Int64
    def self.to_int64(pyobject : PyObject) : Int64
      to_signed_integer(pyobject, Int64, strict: true)
    end

    # Convert a Python object to a Crystal Float64
    def self.to_float64(pyobject : PyObject) : Float64
      to_float(pyobject, Float64, strict: true)
    end

    # Convert a Python object to a Crystal String
    def self.to_string(pyobject : PyObject) : String
      String.new(pyobject)
    end

    # Convert a Python object to a Crystal Bool
    def self.to_bool(pyobject : PyObject) : Bool
      Crython.with_gil do
        unless LibCrythonRuntime.bool_check(pyobject.raw) != 0
          raise TypeError.new(pyobject.get_type_name, "Bool", "Expected Python bool")
        end

        LibPython.object_is_true(pyobject.raw) != 0
      end
    end

    # Check if a Python object is None
    def self.is_none?(pyobject : PyObject) : Bool
      Crython.with_gil do
        LibCrythonRuntime.none_check(pyobject.raw) != 0
      end
    end
  end
end

# Extension methods for PyObject
class Crython::PyObject
  # Helper method to get Python object type name
  def get_type_name : String
    Crython.with_gil do
      type_obj = LibPython.object_type(@raw)
      if type_obj.null?
        LibPython.err_clear
        next "unknown"
      end

      begin
        if type_name = take_python_string(LibPython.object_str(type_obj))
          type_name
        else
          LibPython.err_clear
          "unknown"
        end
      ensure
        LibPython.decref(type_obj)
      end
    end
  end

  # Convert to Crystal Int32
  def to_i32 : Int32
    Crython::Py2Cr.to_int32(self)
  end

  # Convert to Crystal Int64
  def to_i64 : Int64
    Crython::Py2Cr.to_int64(self)
  end

  # Convert to Crystal Float64
  def to_f64 : Float64
    Crython::Py2Cr.to_float64(self)
  end

  # Convert to Crystal Bool
  def to_b : Bool
    Crython::Py2Cr.to_bool(self)
  end

  # Convert to an appropriate Crystal type, accepting Python subclasses.
  def to_cr
    Crython.with_gil do
      if LibCrythonRuntime.bool_check(@raw) != 0
        to_b
      elsif LibCrythonRuntime.long_check(@raw) != 0
        to_i64
      elsif LibCrythonRuntime.float_check(@raw) != 0
        to_f64
      elsif LibCrythonRuntime.unicode_check(@raw) != 0
        Crython::Py2Cr.to_string(self)
      elsif LibCrythonRuntime.bytes_check(@raw) != 0
        to_bytes
      elsif LibCrythonRuntime.none_check(@raw) != 0
        nil
      elsif LibCrythonRuntime.list_check(@raw) != 0
        to_list
      elsif LibCrythonRuntime.tuple_check(@raw) != 0
        to_tuple
      elsif LibCrythonRuntime.dict_check(@raw) != 0
        to_dict
      elsif LibCrythonRuntime.range_check(@raw) != 0
        to_range
      elsif LibCrythonRuntime.complex_check(@raw) != 0
        to_complex
      else
        raise TypeError.new(get_type_name, "Crystal type", "Unsupported Python type")
      end
    end
  end

  # Convert Python complex to Crystal Complex
  def to_complex : Complex
    Crython::Py2Cr.to_complex(self)
  end
end
