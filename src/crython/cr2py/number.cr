struct Number
  def +(other : Crython::PyObject) : Crython::PyObject
    other.__radd__(self)
  end

  def -(other : Crython::PyObject) : Crython::PyObject
    other.__rsub__(self)
  end

  def *(other : Crython::PyObject) : Crython::PyObject
    other.__rmul__(self)
  end

  def /(other : Crython::PyObject) : Crython::PyObject
    other.__rtruediv__(self)
  end

  def //(other : Crython::PyObject) : Crython::PyObject
    other.__rfloordiv__(self)
  end

  def %(other : Crython::PyObject) : Crython::PyObject
    other.__rmod__(self)
  end

  def **(other : Crython::PyObject) : Crython::PyObject
    other.__rpow__(self)
  end

  def <(other : Crython::PyObject) : Crython::PyObject
    to_py.__lt__(other)
  end

  def <=(other : Crython::PyObject) : Crython::PyObject
    to_py.__le__(other)
  end

  def >(other : Crython::PyObject) : Crython::PyObject
    to_py.__gt__(other)
  end

  def >=(other : Crython::PyObject) : Crython::PyObject
    to_py.__ge__(other)
  end

  def ==(other : Crython::PyObject) : Crython::PyObject
    to_py.__eq__(other)
  end

  def !=(other : Crython::PyObject) : Crython::PyObject
    to_py.__ne__(other)
  end
end

struct UInt8
  def to_py : Crython::PyObject
    Crython.with_gil do
      ptr = Crython::LibPython.long_from_unsigned_long(self)
      Crython::PyObject.from_owned(ptr)
    end
  end

  def self.new(pyobject : Crython::PyObject) : UInt8
    Crython::Py2Cr.to_unsigned_integer(pyobject, UInt8)
  end
end

struct Int8
  def to_py : Crython::PyObject
    Crython.with_gil do
      ptr = Crython::LibPython.long_from_long(self)
      Crython::PyObject.from_owned(ptr)
    end
  end

  def self.new(pyobject : Crython::PyObject) : Int8
    Crython::Py2Cr.to_signed_integer(pyobject, Int8)
  end
end

struct UInt16
  def to_py : Crython::PyObject
    Crython.with_gil do
      ptr = Crython::LibPython.long_from_unsigned_long(self)
      Crython::PyObject.from_owned(ptr)
    end
  end

  def self.new(pyobject : Crython::PyObject) : UInt16
    Crython::Py2Cr.to_unsigned_integer(pyobject, UInt16)
  end
end

struct Int16
  def to_py : Crython::PyObject
    Crython.with_gil do
      ptr = Crython::LibPython.long_from_long(self)
      Crython::PyObject.from_owned(ptr)
    end
  end

  def self.new(pyobject : Crython::PyObject) : Int16
    Crython::Py2Cr.to_signed_integer(pyobject, Int16)
  end
end

struct UInt32
  def to_py : Crython::PyObject
    Crython.with_gil do
      ptr = Crython::LibPython.long_from_unsigned_long(self)
      Crython::PyObject.from_owned(ptr)
    end
  end

  def self.new(pyobject : Crython::PyObject) : UInt32
    Crython::Py2Cr.to_unsigned_integer(pyobject, UInt32)
  end
end

struct Int32
  def to_py : Crython::PyObject
    Crython.with_gil do
      ptr = Crython::LibPython.long_from_long(self)
      Crython::PyObject.from_owned(ptr)
    end
  end

  def self.new(pyobject : Crython::PyObject) : Int32
    Crython::Py2Cr.to_signed_integer(pyobject, Int32)
  end
end

struct UInt64
  def to_py : Crython::PyObject
    Crython.with_gil do
      ptr = Crython::LibPython.long_from_unsigned_long_long(self)
      Crython::PyObject.from_owned(ptr)
    end
  end

  def self.new(pyobject : Crython::PyObject) : UInt64
    Crython::Py2Cr.to_unsigned_integer(pyobject, UInt64)
  end
end

struct Int64
  def to_py : Crython::PyObject
    Crython.with_gil do
      ptr = Crython::LibPython.long_from_long_long(self)
      Crython::PyObject.from_owned(ptr)
    end
  end

  def self.new(pyobject : Crython::PyObject) : Int64
    Crython::Py2Cr.to_signed_integer(pyobject, Int64)
  end
end

struct UInt128
  def to_py : Crython::PyObject
    Crython.with_gil do
      str_repr = to_s
      py_str = Crython::LibPython.unicode_from_string(str_repr)
      ptr = begin
        Crython::LibPython.long_from_unicode_object(py_str, 10)
      ensure
        Crython::LibPython.decref(py_str)
      end
      Crython::PyObject.from_owned(ptr)
    end
  end

  def self.new(pyobject : Crython::PyObject) : UInt128
    Crython::Py2Cr.to_wide_integer(pyobject, UInt128)
  end
end

struct Int128
  def to_py : Crython::PyObject
    Crython.with_gil do
      str_repr = to_s
      py_str = Crython::LibPython.unicode_from_string(str_repr)
      ptr = begin
        Crython::LibPython.long_from_unicode_object(py_str, 10)
      ensure
        Crython::LibPython.decref(py_str)
      end
      Crython::PyObject.from_owned(ptr)
    end
  end

  def self.new(pyobject : Crython::PyObject) : Int128
    Crython::Py2Cr.to_wide_integer(pyobject, Int128)
  end
end

struct Float32
  def to_py : Crython::PyObject
    Crython.with_gil do
      ptr = Crython::LibPython.float_from_double(to_f64)
      Crython::PyObject.from_owned(ptr)
    end
  end

  def self.new(pyobject : Crython::PyObject) : Float32
    Crython::Py2Cr.to_float(pyobject, Float32)
  end
end

struct Float64
  def to_py : Crython::PyObject
    Crython.with_gil do
      ptr = Crython::LibPython.float_from_double(self)
      Crython::PyObject.from_owned(ptr)
    end
  end

  def self.new(pyobject : Crython::PyObject) : Float64
    Crython::Py2Cr.to_float(pyobject, Float64)
  end
end
