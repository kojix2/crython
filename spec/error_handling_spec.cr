require "./spec_helper"

describe "Error handling" do
  describe "numeric conversion" do
    it "preserves valid sentinel values and captures Python integer overflow" do
      with_crython do
        Int64.new((-1_i64).to_py).should eq(-1_i64)
        UInt64.new(UInt64::MAX.to_py).should eq(UInt64::MAX)
        large = Crython.eval("2**63")
        error = expect_raises(Crython::ValueError, /Integer overflow/) { Int64.new(large) }
        error.python_error.try(&.type_name).should eq("OverflowError")
        expect_raises(Crython::ValueError, /Integer overflow/) { large.to_i64 }
        expect_raises(Crython::ValueError, /Integer overflow/) { UInt64.new((-1).to_py) }
        Crython.err_occurred?.should be_false
        Crython.eval("6 * 7").to_i64.should eq(42)
      end
    end

    it "raises a Crython error when an integer cannot fit the requested type" do
      with_crython do
        expect_raises(Crython::ValueError, /Integer overflow/) { Int8.new(128.to_py) }
        expect_raises(Crython::ValueError, /Integer overflow/) { UInt8.new(256.to_py) }
        expect_raises(Crython::ValueError, /Integer overflow/) { Crython.eval("2**31").to_i32 }
        expect_raises(Crython::ValueError, /Integer overflow/) { Int128.new(Crython.eval("2**127")) }
        expect_raises(Crython::ValueError, /Integer overflow/) { UInt128.new(Crython.eval("2**128")) }
        Crython.err_occurred?.should be_false
      end
    end

    it "captures Python type errors before using numeric return values" do
      with_crython do
        invalid = "abc".to_py
        error = expect_raises(Crython::TypeError) { Float64.new(invalid) }
        error.python_error.try(&.type_name).should eq("TypeError")
        expect_raises(Crython::TypeError) { Float32.new(invalid) }
        expect_raises(Crython::TypeError) { Int64.new(invalid) }
        expect_raises(Crython::TypeError) { UInt64.new(invalid) }
        expect_raises(Crython::TypeError) { Complex.new(invalid) }
        expect_raises(Crython::ValueError) { Int128.new(invalid) }
        Float64.new((-1.0).to_py).should eq(-1.0)
        Complex.new(Complex.new(-1.0, -1.0).to_py).should eq(Complex.new(-1.0, -1.0))
        Crython.err_occurred?.should be_false
      end
    end

    it "converts wide integers using their value even when Python customizes their display" do
      with_crython do
        Crython.exec("class DisplayInt(int):\n    def __str__(self): return '0'")
        Int128.new(Crython.eval("DisplayInt(2**100)")).should eq(1_i128 << 100)
        UInt128.new("123".to_py).should eq(123_u128)
      end
    end

    it "raises on finite Float32 overflow and accepts Python infinities and NaNs" do
      with_crython do
        expect_raises(Crython::ValueError, /Float overflow/) { Float32.new(1e40.to_py) }
        Float32.new(Float64::INFINITY.to_py).should eq(Float32::INFINITY)
        Float32.new(Float64::NAN.to_py).nan?.should be_true
        Float64.new(42.to_py).should eq(42.0)
      end
    end
  end

  describe "ImportError" do
    it "raises ImportError for non-existent module" do
      with_crython do
        expect_raises(Crython::ImportError, /Error importing module: non_existent_module/) do
          Crython.import("non_existent_module")
        end
      end
    end
  end

  describe "AttributeError" do
    it "raises AttributeError for non-existent attribute" do
      with_crython do
        mod = Crython.import("math")
        expect_raises(Crython::AttributeError, /Error accessing attribute 'non_existent_attribute'/) do
          mod.non_existent_attribute
        end
      end
    end
  end

  describe "CallError" do
    it "raises CallError when calling a method with invalid arguments" do
      with_crython do
        mod = Crython.import("math")
        expect_raises(Crython::CallError, /Error calling method 'sqrt'/) do
          # sqrt expects a number, not a string
          mod.sqrt("not a number")
        end
      end
    end
  end

  describe "ItemError" do
    pending "NumPy tests are skipped if NumPy is not available" do
      it "raises ItemError when accessing an invalid index" do
        with_crython do
          np = Crython.import("numpy")
          array = np.array([1, 2, 3])
          expect_raises(Crython::ItemError) do
            # Accessing index 10 which is out of bounds
            array[10]
          end
        end
      end

      it "raises ItemError when setting an invalid index" do
        with_crython do
          np = Crython.import("numpy")
          array = np.array([1, 2, 3])
          expect_raises(Crython::ItemError) do
            # Setting index 10 which is out of bounds
            array[10] = 100
          end
        end
      end
    end
  end

  describe "TypeError" do
    it "raises TypeError when converting incompatible types" do
      with_crython do
        # Create a Python object with an unsupported type (e.g., a custom class)
        Crython.exec(<<-PYTHON
          class CustomClass:
              pass

          custom_obj = CustomClass()
          PYTHON
        )

        mod = Crython.import("__main__")
        custom_obj = mod.custom_obj

        expect_raises(Crython::TypeError, /Unsupported Python type/) do
          custom_obj.to_cr
        end
      end
    end
  end

  describe "ValueError" do
    it "raises ValueError for invalid values" do
      with_crython do
        mod = Crython.import("math")
        expect_raises(Crython::CallError, /ValueError/) do
          mod.sqrt(-1) # sqrt of negative number
        end
      end
    end

    it "raises ValueError for integer overflow" do
      with_crython do
        # Create a Python integer that's too large for Crystal's Int64
        Crython.exec(<<-PYTHON
          huge_int = 2**100  # Much larger than Int64.MAX
          PYTHON
        )

        mod = Crython.import("__main__")
        huge_int = mod.huge_int

        # This should raise a ValueError when trying to convert to Crystal
        expect_raises(Crython::ValueError, /overflow/i) do
          huge_int.to_cr
        end
      end
    end
  end

  describe "Error information extraction" do
    it "extracts Python error type information" do
      with_crython do
        mod = Crython.import("math")
        mod.sqrt("not a number")
      rescue e : Crython::CallError
        # Convert message to string to handle nil case
        message = e.message.to_s
        message.should_not eq("")
        message.should contain("TypeError")
      end
    end
  end

  describe "Nested error handling" do
    it "handles errors in nested Python calls" do
      with_crython do
        Crython.exec(<<-PYTHON
          def outer_function():
              return inner_function()

          def inner_function():
              raise ValueError("Inner function error")
          PYTHON
        )

        mod = Crython.import("__main__")
        expect_raises(Crython::CallError, /ValueError/) do
          mod.outer_function
        end
      end
    end
  end
end
