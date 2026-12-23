require "./spec_helper"
require "../src/crython/big"

describe BigInt do
  it "converts Python integers explicitly without changing the default conversion" do
    with_crython do
      py_int = Crython.eval("2**200 + 17")
      expected = (1.to_big_i << 200) + 17
      py_int.to_big_i.should eq(expected)
      BigInt.new(py_int).should eq(expected)
      expect_raises(Crython::ValueError, "Integer overflow") { py_int.to_cr }
      Crython.eval("42").to_cr.should be_a(Int64)
      Crython.eval("0").to_big_i.should eq(0.to_big_i)
    end
  end

  it "round-trips both signs beyond Python's default decimal digit limit" do
    with_crython do
      magnitude = (1.to_big_i << 16_384) + 17
      positive = Crython.eval("(1 << 16384) + 17")
      positive.to_big_i.should eq(magnitude)
      Crython.eval("-((1 << 16384) + 17)").to_big_i.should eq(-magnitude)

      converted = (-magnitude).to_py
      converted.get_type_name.should eq("<class 'int'>")
      ((converted + positive) == 0).to_b.should be_true
      magnitude.to_py.to_big_i.should eq(magnitude)
      0.to_big_i.to_py.to_i64.should eq(0_i64)
    end
  end

  it "reads an int subclass by value and rejects non-integers" do
    with_crython do
      Crython.exec("class BigIntWithDisplay(int):\n    def __str__(self): return '0'")
      Crython.eval("BigIntWithDisplay(-42)").to_big_i.should eq((-42).to_big_i)
      expect_raises(Crython::TypeError, "Expected Python int") { "42".to_py.to_big_i }
      expect_raises(Crython::TypeError, "Expected Python int") { BigInt.new(42.0.to_py) }
      Crython.err_occurred?.should be_false
    end
  end
end
