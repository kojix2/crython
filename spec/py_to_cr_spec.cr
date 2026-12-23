require "./spec_helper"

describe "Python bytes conversion" do
  it "returns owned writable Bytes through all conversion entry points" do
    with_crython do
      py_bytes = Crython.eval("b'\\x41\\x00\\xff'")
      expected = Bytes[0x41, 0x00, 0xFF]
      copy = py_bytes.to_bytes
      copy.should eq(expected)
      py_bytes.to_cr.should be_a(Bytes)
      py_bytes.to_cr.should eq(expected)
      Bytes.new(py_bytes).should eq(expected)

      copy[0] = 0x42_u8
      py_bytes.call("hex").to_s.should eq("4100ff")
    end
  end

  it "converts bytes subclasses and bytes inside typed collections" do
    with_crython do
      Crython.exec("class ConversionBytes(bytes):\n    def __bytes__(self): return b'display'")
      values = Crython.eval("[ConversionBytes(b'\\x00\\xff'), b'']")
      results = values.to_a(Bytes)
      results.should eq([Bytes[0x00, 0xFF], Bytes.empty])
    end
  end

  it "rejects text and other buffer types" do
    with_crython do
      expect_raises(Crython::TypeError, "Expected Python bytes") { "hi".to_py.to_bytes }
      expect_raises(Crython::TypeError, "Expected Python bytes") { Bytes.new(Crython.eval("bytearray(b'hi')")) }
      expect_raises(Crython::TypeError, "Expected Python bytes") { Crython.eval("memoryview(b'hi')").to_bytes }
      Crython.err_occurred?.should be_false
    end
  end
end

describe "Python range conversion" do
  it "converts step-one ranges to Int64 ranges with an exclusive endpoint" do
    with_crython do
      py_range = Crython.eval("range(-2, 3)")
      py_range.to_range.should eq(-2_i64...3_i64)
      py_range.to_cr.should eq(-2_i64...3_i64)
      Crython.eval("range(5, 1)").to_range.to_a.should be_empty
      Crython.eval("range(-9223372036854775808, -9223372036854775808)").to_range.should eq(Int64::MIN...Int64::MIN)
    end
  end

  it "round-trips an inclusive Int64 maximum without enumerating the range" do
    with_crython do
      range = Int64::MIN..Int64::MAX
      range.to_py.to_range.should eq(range)
      (Int64::MAX..Int64::MAX).to_py.to_range.to_a.should eq([Int64::MAX])
    end
  end

  it "rejects ranges with a step other than one" do
    with_crython do
      expect_raises(Crython::ValueError, "step must be 1") { Crython.eval("range(0, 6, 2)").to_cr }
      expect_raises(Crython::ValueError, "step must be 1") { Crython.eval("range(4, 0, -1)").to_range }
    end
  end

  it "rejects endpoints that cannot be represented with Int64" do
    with_crython do
      expect_raises(Crython::ValueError, "Integer overflow") { Crython.eval("range(0, 9223372036854775809)").to_range }
      expect_raises(Crython::ValueError, "Integer overflow") { Crython.eval("range(-9223372036854775809, 0)").to_cr }
      Crython.err_occurred?.should be_false
    end
  end

  it "rejects other objects, including slices" do
    with_crython do
      expect_raises(Crython::TypeError, "Expected Python range") { Crython.eval("slice(1, 4)").to_range }
    end
  end
end

describe Number do
  describe UInt8 do
    it "converts from Python" do
      with_crython do
        pyobject = 255.to_py
        UInt8.new(pyobject).should eq(255)
      end
    end
  end

  describe Int8 do
    it "converts from Python" do
      with_crython do
        pyobject = (-128).to_py
        Int8.new(pyobject).should eq(-128)
      end
    end
  end

  describe UInt16 do
    it "converts from Python" do
      with_crython do
        pyobject = 65535.to_py
        UInt16.new(pyobject).should eq(65535)
      end
    end
  end

  describe Int16 do
    it "converts from Python" do
      with_crython do
        pyobject = (-32768).to_py
        Int16.new(pyobject).should eq(-32768)
      end
    end
  end

  describe UInt32 do
    it "converts from Python" do
      with_crython do
        pyobject = 4294967295.to_py
        UInt32.new(pyobject).should eq(4294967295)
      end
    end
  end

  describe Int32 do
    it "converts from Python" do
      with_crython do
        pyobject = (-2147483648).to_py
        Int32.new(pyobject).should eq(-2147483648)
      end
    end
  end

  describe UInt64 do
    it "converts from Python" do
      with_crython do
        pyobject = 18446744073709551615_u64.to_py
        UInt64.new(pyobject).should eq(18446744073709551615_u64)
      end
    end
  end

  describe Int64 do
    it "converts from Python" do
      with_crython do
        pyobject = (-9223372036854775808_i64).to_py
        Int64.new(pyobject).should eq(-9223372036854775808_i64)
      end
    end
  end

  describe UInt128 do
    it "converts from Python" do
      with_crython do
        pyobject = 340282366920938463463374607431768211455_u128.to_py
        UInt128.new(pyobject).should eq(340282366920938463463374607431768211455_u128)
      end
    end
  end

  describe Int128 do
    it "converts from Python" do
      with_crython do
        pyobject = (-170141183460469231731687303715884105728_i128).to_py
        Int128.new(pyobject).should eq(-170141183460469231731687303715884105728_i128)
      end
    end
  end

  describe Float32 do
    it "converts from Python" do
      with_crython do
        pyobject = 3.14.to_py
        Float32.new(pyobject).should eq(3.14.to_f32)
      end
    end
  end

  describe Float64 do
    it "converts from Python" do
      with_crython do
        pyobject = 3.14.to_py
        Float64.new(pyobject).should eq(3.14)
      end
    end
  end

  describe Bool do
    it "converts from Python" do
      with_crython do
        py_true = true.to_py
        Bool.new(py_true).should be_true
        py_false = false.to_py
        Bool.new(py_false).should be_false
      end
    end

    it "to_cr" do
      with_crython do
        py_true = true.to_py
        py_false = false.to_py
        py_true.to_cr.should be_true
        py_false.to_cr.should be_false
      end
    end

    it "extracts Python booleans using to_bool and its to_b alias" do
      with_crython do
        py_true = true.to_py
        py_false = false.to_py
        py_true.to_bool.should be_true
        py_false.to_bool.should be_false
        py_true.to_b.should be_true
        py_false.to_b.should be_false
        expect_raises(Crython::TypeError, "Expected Python bool") { 0.to_py.to_bool }
        expect_raises(Crython::TypeError, "Expected Python bool") { 0.to_py.to_b }
      end
    end

    it "applies Python truth-value rules to conditions and Bool.new" do
      with_crython do
        {"None", "False", "0", "''", "[]", "{}"}.each do |source|
          value = Crython.eval(source)
          value.truthy?.should be_false
          Bool.new(value).should be_false
        end
        {"True", "1", "[0]"}.each do |source|
          value = Crython.eval(source)
          value.truthy?.should be_true
          Bool.new(value).should be_true
        end

        (1.to_py == 2).truthy?.should be_false
      end
    end

    it "propagates and clears errors raised during Python truth testing" do
      with_crython do
        Crython.exec("class FailingTruthTest:\n    def __bool__(self): raise ValueError('truth test failed')")
        value = Crython.eval("FailingTruthTest()")

        error = expect_raises(Crython::CallError, "truth test failed") { value.truthy? }
        error.python_error.try(&.type_name).should eq("ValueError")
        Crython.err_occurred?.should be_false

        error = expect_raises(Crython::CallError, "truth test failed") { Bool.new(value) }
        error.python_error.try(&.type_name).should eq("ValueError")
        Crython.err_occurred?.should be_false
        Crython.eval("42").to_i64.should eq(42)
      end
    end
  end

  describe Nil do
    it "converts from Python" do
      with_crython do
        pyobject = nil.to_py
        Nil.new(pyobject).should be_nil
      end
    end

    it "to_cr" do
      with_crython do
        pyobject = nil.to_py
        pyobject.to_cr.should be_nil
      end
    end
  end

  describe Complex do
    it "converts from Python" do
      with_crython do
        pyobject = Complex.new(3.14, 2.71).to_py
        Complex.new(pyobject).should eq(Complex.new(3.14, 2.71))
      end
    end
  end

  describe "to_cr method" do
    it "converts Python int to Crystal Int64" do
      with_crython do
        pyobject = 42.to_py
        pyobject.to_cr.should eq(42)
        pyobject.to_cr.should be_a(Int64)
      end
    end

    it "converts Python float to Crystal Float64" do
      with_crython do
        pyobject = 3.14.to_py
        pyobject.to_cr.should eq(3.14)
        pyobject.to_cr.should be_a(Float64)
      end
    end

    it "converts Python str to Crystal String" do
      with_crython do
        pyobject = "hello".to_py
        pyobject.to_cr.should eq("hello")
        pyobject.to_cr.should be_a(String)
      end
    end

    it "converts Python bool to Crystal Bool" do
      with_crython do
        py_true = true.to_py
        py_false = false.to_py
        py_true.to_cr.should be_true
        py_true.to_cr.should be_a(Bool)
        py_false.to_cr.should be_false
        py_false.to_cr.should be_a(Bool)
      end
    end

    it "converts Python None to Crystal nil" do
      with_crython do
        pyobject = nil.to_py
        pyobject.to_cr.should be_nil
        pyobject.to_cr.should be_a(Nil)
      end
    end

    it "converts Python list to Crystal Array(PyObject)" do
      with_crython do
        pyobject = [1, 2, 3].to_py
        result = pyobject.to_cr
        result.should be_a(Array(Crython::PyObject))
        array = result.as(Array(Crython::PyObject))
        array.size.should eq(3)
        array[0].to_cr.should eq(1)
        array[1].to_cr.should eq(2)
        array[2].to_cr.should eq(3)
      end
    end

    it "converts Python tuple to Crystal Array(PyObject)" do
      with_crython do
        # Create a Python tuple
        py_code = "import sys; sys.modules['__main__'].__dict__['result'] = (1, 2, 3)"
        Crython.exec(py_code)
        sys = Crython.import("sys")
        main_dict = sys.modules["__main__"].__dict__
        pyobject = main_dict["result"]

        result = pyobject.to_cr
        result.should be_a(Array(Crython::PyObject))
        array = result.as(Array(Crython::PyObject))
        array.size.should eq(3)
        array[0].to_cr.should eq(1)
        array[1].to_cr.should eq(2)
        array[2].to_cr.should eq(3)
      end
    end

    it "converts Python dict to Crystal Hash(PyObject, PyObject)" do
      with_crython do
        # Create a Python dict
        py_code = "import sys; sys.modules['__main__'].__dict__['result'] = {'a': 1, 'b': 2, 'c': 3}"
        Crython.exec(py_code)
        sys = Crython.import("sys")
        main_dict = sys.modules["__main__"].__dict__
        pyobject = main_dict["result"]

        result = pyobject.to_cr
        result.should be_a(Hash(Crython::PyObject, Crython::PyObject))
        hash = result.as(Hash(Crython::PyObject, Crython::PyObject))
        hash.size.should eq(3)

        # Get keys and convert them to strings for comparison
        keys = hash.keys.map { |k| k.to_cr.as(String) }.sort!
        keys.should eq(["a", "b", "c"])

        # Check values
        values = hash.values.map { |v| v.to_cr.as(Int64) }.sort!
        values.should eq([1, 2, 3])
      end
    end

    it "converts Python complex to Crystal Complex" do
      with_crython do
        # Create a Python complex
        py_code = "import sys; sys.modules['__main__'].__dict__['result'] = complex(3.14, 2.71)"
        Crython.exec(py_code)
        sys = Crython.import("sys")
        main_dict = sys.modules["__main__"].__dict__
        pyobject = main_dict["result"]

        result = pyobject.to_cr
        result.should be_a(Complex)
        complex = result.as(Complex)
        complex.real.should be_close(3.14, 0.0001)
        complex.imag.should be_close(2.71, 0.0001)
      end
    end

    it "handles large integers with overflow check" do
      with_crython do
        # Create a Python int that's large but within Int64 range
        py_code = "import sys; sys.modules['__main__'].__dict__['result'] = 2**60"
        Crython.exec(py_code)
        sys = Crython.import("sys")
        main_dict = sys.modules["__main__"].__dict__
        pyobject = main_dict["result"]

        # Should convert to Int64 via string representation
        result = pyobject.to_cr
        result.should be_a(Int64)
        int = result.as(Int64)
        int.should eq(2_i64**60)
      end
    end
  end

  # describe Symbol do
  #   it "converts from Python" do
  #     with_crython do
  #       pyobject = :hello.to_py
  #       expect_raises(RuntimeError) do
  #         Symbol.new(pyobject)
  #       end
  #     end
  #   end
  # end

  describe String do
    it "converts from Python" do
      with_crython do
        pyobject = "Hello, World!".to_py
        String.new(pyobject).should eq("Hello, World!")
      end
    end

    it "converts the contents of a str subclass independently of its display string" do
      with_crython do
        Crython.exec("class ConversionStr(str):\n    def __str__(self): return 'display'")
        value = Crython.eval("ConversionStr('value\\x00text')")
        String.new(value).should eq("value\0text")
        Crython::Py2Cr.to_string(value).should eq("value\0text")
        value.to_cr.should eq("value\0text")
        value.to_s.should eq("display")
      end
    end

    it "raises the same type error from both string conversion entry points" do
      with_crython do
        value = 42.to_py
        expect_raises(Crython::TypeError, "Expected Python str") { String.new(value) }
        expect_raises(Crython::TypeError, "Expected Python str") { Crython::Py2Cr.to_string(value) }
        Crython.err_occurred?.should be_false
      end
    end
  end

  describe Char do
    it "converts from Python" do
      with_crython do
        pyobject = '@'.to_py
        Char.new(pyobject).should eq('@')
      end
    end
  end

  describe Array do
    it "converts from Python" do
      with_crython do
        pyobject = [1, 2, 3].to_py
        Array(Int32).new(pyobject).should eq([1, 2, 3])
      end
    end

    # it "converts from Python with different types" do
    #   with_crython do
    #     pyobject = [1, 2.0, "3"].to_py
    #     Array(Int32 | Float64 | String).new(pyobject).should eq([1, 2.0, "3"])
    #   end
    # end

    it "converts from Python with nested arrays" do
      with_crython do
        pyobject = [[1, 2], [3, 4], [5, 6]].to_py
        Array(Array(Int32)).new(pyobject).should eq([[1, 2], [3, 4], [5, 6]])
      end
    end

    it "accepts list and tuple subclasses in both array conversions" do
      with_crython do
        Crython.exec("class ConversionList(list): pass\nclass ConversionTuple(tuple): pass")
        {"ConversionList([1, 2])", "ConversionTuple([1, 2])"}.each do |source|
          value = Crython.eval(source)
          value.to_a(Int32).should eq([1, 2])
          Array(Int32).new(value).should eq([1, 2])
        end
      end
    end
  end

  describe Hash do
    it "converts from Python" do
      with_crython do
        pyobject = {"a" => 1, "b" => 2, "c" => 3}.to_h.to_py
        Hash(String, Int32).new(pyobject).should eq({"a" => 1, "b" => 2, "c" => 3})
      end
    end

    it "accepts dict subclasses in both hash conversions" do
      with_crython do
        Crython.exec("class ConversionDict(dict): pass")
        value = Crython.eval("ConversionDict({'a': 1})")
        value.to_h(String, Int32).should eq({"a" => 1})
        Hash(String, Int32).new(value).should eq({"a" => 1})
      end
    end

    it "converts the original entries even when an element conversion mutates the dict" do
      with_crython do
        Crython.exec(<<-PYTHON)
          class ClearingIndex:
              def __index__(self):
                  conversion_dict.clear()
                  return 1
          conversion_dict = {'a': ClearingIndex(), 'b': 2}
          PYTHON
        Hash(String, Int32).new(Crython.eval("conversion_dict")).should eq({"a" => 1, "b" => 2})
        Crython.eval("conversion_dict").to_h(String, Int32).should be_empty
      end
    end

    # it "converts from Python with different types" do
    #   with_crython do
    #     pyobject = {a: 1, b: 2.0, c: "3"}.to_py
    #     Hash(Symbol, Int32 | Float64 | String).new(pyobject).should eq({a: 1, b: 2.0, c: "3"})
    #   end
    # end
  end

  describe "typed tuple conversion" do
    it "preserves individual element types, including in tuples from a Python subclass" do
      with_crython do
        Crython.exec("class TypedConversionTuple(tuple): pass")
        value = Crython.eval("TypedConversionTuple([1, 'two'])")
        result = Crython::Py2Cr.to_tuple(value, Int32, String)
        result.should be_a(Tuple(Int32, String))
        result.should eq({1, "two"})
        value.to_tuple.map(&.to_cr).should eq([1_i64, "two"])
      end
    end

    it "handles empty tuples and checks the requested arity" do
      with_crython do
        empty = Crython.eval("()")
        Crython::Py2Cr.to_tuple(empty).size.should eq(0)
        expect_raises(Crython::ValueError, "Tuple size mismatch") { Crython::Py2Cr.to_tuple(empty, Int32) }
        expect_raises(Crython::TypeError, "Expected Python tuple") { Crython.eval("[]").to_tuple }
        Crython.err_occurred?.should be_false
      end
    end
  end
end
