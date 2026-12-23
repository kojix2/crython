module Crython::Py2Cr
  def self.to_signed_integer(pyobject : PyObject, type : T.class, *, strict = false) : T forall T
    Crython.with_gil do
      if strict && LibCrythonRuntime.long_check(pyobject.raw) == 0
        raise TypeError.new(pyobject.get_type_name, type.to_s, "Expected Python int")
      end

      value = checked_number(pyobject, type, "Integer") { LibPython.long_as_long_long(pyobject.raw) }
      narrow_integer(value, type)
    end
  end

  def self.to_unsigned_integer(pyobject : PyObject, type : T.class) : T forall T
    Crython.with_gil do
      value = checked_number(pyobject, type, "Integer") { LibPython.long_as_unsigned_long_long(pyobject.raw) }
      narrow_integer(value, type)
    end
  end

  def self.to_wide_integer(pyobject : PyObject, type : T.class) : T forall T
    Crython.with_gil do
      if LibCrythonRuntime.unicode_check(pyobject.raw) != 0
        next parse_integer(String.new(pyobject), type, 10)
      end

      parse_integer(integer_hex(pyobject, type), type, 16)
    end
  end

  def self.to_float(pyobject : PyObject, type : T.class, *, strict = false) : T forall T
    Crython.with_gil do
      if strict && LibCrythonRuntime.float_check(pyobject.raw) == 0
        raise TypeError.new(pyobject.get_type_name, type.to_s, "Expected Python float")
      end

      value = checked_number(pyobject, type, "Float") { LibPython.float_as_double(pyobject.raw) }
      begin
        type.new(value)
      rescue OverflowError
        raise ValueError.new("Float overflow converting to #{type}")
      end
    end
  end

  def self.to_complex(pyobject : PyObject) : Complex
    Crython.with_gil do
      real = checked_number(pyobject, Complex, "Complex") { LibPython.complex_real_as_double(pyobject.raw) }
      imag = checked_number(pyobject, Complex, "Complex") { LibPython.complex_imag_as_double(pyobject.raw) }
      Complex.new(real, imag)
    end
  end

  # Hex keeps the integer's value without invoking __str__ or Python's decimal digit limit.
  private def self.integer_hex(pyobject : PyObject, type) : String
    text = checked_number(pyobject, type, "Integer") { LibPython.number_to_base(pyobject.raw, 16) }
    begin
      chars = checked_number(pyobject, type, "Integer") { LibPython.unicode_as_utf8(text) }
      String.new(chars)
    ensure
      LibPython.decref(text)
    end
  end

  private def self.checked_number(pyobject : PyObject, type, kind : String, &)
    value = yield
    return value if LibPython.err_occurred.null?

    error = Crython.capture_python_error
    case error.try(&.type_name)
    when "TypeError"
      raise TypeError.new(pyobject.get_type_name, type.to_s, error.try(&.to_s), error)
    when "OverflowError"
      raise ValueError.new("#{kind} overflow converting to #{type}: #{error}", error)
    else
      raise ValueError.new("#{kind} conversion error for #{type}: #{error}", error)
    end
  end

  private def self.narrow_integer(value, type : T.class) : T forall T
    type.new(value)
  rescue OverflowError
    raise ValueError.new("Integer overflow converting to #{type}")
  end

  private def self.parse_integer(text : String, type : T.class, base : Int32) : T forall T
    type.new(text, base: base, prefix: base == 16)
  rescue ArgumentError
    if base == 16
      raise ValueError.new("Integer overflow converting to #{type}")
    end
    raise ValueError.new("Invalid integer value for #{type}")
  end
end
