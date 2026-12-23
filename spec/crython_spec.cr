require "./spec_helper"

private class FailingToPy
  def to_py : Crython::PyObject
    raise Crython::CrythonError.new("intentional conversion failure")
  end
end

describe Crython do
  it "has a version" do
    Crython::VERSION.should be_a(String)
  end

  it "loads" do
    Crython.init
    Crython.initialized?.should be_true
    Crython.initialized?.should be_true
  end

  it "embeds Python" do
    with_crython do
      Crython.initialized?.should be_true
    end
    Crython.initialized?.should be_true
    Crython.initialized?.should be_true
  end

  it "gets Python version" do
    with_crython do
      Crython.python_version.should be_a(String)
    end
  end

  it "gets Python build info" do
    with_crython do
      Crython.python_build_info.should be_a(String)
    end
  end

  it "gets Python compiler" do
    with_crython do
      Crython.python_compiler.should be_a(String)
    end
  end

  it "raises error" do
    with_crython do
      Crython.err_occurred?.should be_false
      math = Crython.import("math")
      Crython.with_gil { Crython::LibPython.object_get_attr_string(math.to_unsafe, "non_existent_attribute".to_unsafe) }
      Crython.err_occurred?.should be_true
      Crython.clear_error
      Crython.err_occurred?.should be_false
    end
  end

  it "imports a Python module" do
    with_crython do
      mod = Crython.import("math")
      mod.should be_a(Crython::PyObject)
    end
  end

  it "imports a Python module with import?" do
    with_crython do
      mod = Crython.import?("math")
      mod.should be_a(Crython::PyObject)
    end
  end

  it "returns nil with import? for non-existent module" do
    with_crython do
      mod = Crython.import?("non_existent_module")
      mod.should be_nil
    end
  end

  it "evaluates Python expressions and returns a PyObject" do
    with_crython do
      result = Crython.eval("1 + 2")
      result.should be_a(Crython::PyObject)
      result.to_cr.should eq(3)
    end
  end

  it "raises guidance when eval is used with statements" do
    with_crython do
      expect_raises(Crython::CrythonError, /Use Crython.exec for statements/) do
        Crython.eval("x = 10")
      end
    end
  end

  it "executes Python statements with exec" do
    with_crython do
      Crython.exec("x = 10")
      value = Crython.eval("x")
      value.to_cr.should eq(10)
    end
  end

  it "exposes Python exception details and traceback" do
    with_crython do
      error = expect_raises(Crython::CrythonError) { Crython.eval("1 / 0") }
      details = error.python_error.as(Crython::PythonErrorInfo)
      details.type_name.should eq("ZeroDivisionError")
      details.message.should contain("division by zero")
      details.traceback.as(String).should contain("ZeroDivisionError")
    end
  end

  it "clears Python error state after exception extraction" do
    with_crython do
      expect_raises(Crython::CrythonError, /ZeroDivisionError: division by zero/) do
        Crython.eval("1 / 0")
      end
      Crython.err_occurred?.should be_false
      Crython.eval("6 * 7").to_i64.should eq(42)
    end
  end

  it "turns SystemExit into a Crython error and remains usable" do
    with_crython do
      expect_raises(Crython::CrythonError, /SystemExit/) do
        Crython.exec("raise SystemExit(7)")
      end
      Crython.eval("6 * 7").to_i64.should eq(42)
    end
  end

  it "cleans up partially constructed containers after conversion failure" do
    with_crython do
      failing = FailingToPy.new

      expect_raises(Crython::CrythonError, /intentional conversion failure/) { [1, failing].to_py }
      expect_raises(Crython::CrythonError, /intentional conversion failure/) { {1, failing}.to_py }
      expect_raises(Crython::CrythonError, /intentional conversion failure/) { {"ok" => 1, "bad" => failing}.to_py }
      expect_raises(Crython::CrythonError, /intentional conversion failure/) { NamedTuple.new(ok: 1, bad: failing).to_py }

      Crython.eval("6 * 7").to_i64.should eq(42)
    end
  end

  it "keeps source wrappers valid after container conversion" do
    with_crython do
      value = "still alive".to_py
      key = "key".to_py

      begin
        [value, value].to_py
        {value, value}.to_py
        {key => value}.to_py
        NamedTuple.new(value: value).to_py
      end
      GC.collect

      value.to_cr.should eq("still alive")
      key.to_cr.should eq("key")
    end
  end

  it "preserves embedded NUL bytes in strings" do
    with_crython do
      value = "before\0after"
      value.to_py.to_cr.should eq(value)
      String.new(value.to_py).should eq(value)
    end
  end

  it "invokes a callable object directly" do
    with_crython do
      Crython.exec("def __crython_add(a, b):\n    return a + b")
      callable = Crython.import("__main__").attr("__crython_add")
      callable.invoke(20, 22).to_i64.should eq(42)
    end
  end

  it "initializes idempotently" do
    Crython.init
    Crython.init
    Crython.eval("40 + 2").to_i64.should eq(42)
  end
  it "runs concurrent callers from other OS threads on the Python thread" do
    with_crython do
      caller = Thread.current
      owner = Crython.with_gil { Thread.current }
      owner.should_not be(caller)
      values = Crython.eval("[40, 2]")
      Crython.exec("__crython_thread_counter = 0")
      threads = Array(Thread).new(4) do
        Thread.new do
          Crython.init
          values[0].to_i64.should eq(40)
          Crython.with_gil do
            Thread.current.should be(owner)
            Crython.exec("__crython_thread_counter += 1")
            Crython.eval("40 + 2").to_i64.should eq(42)
          end
          error = expect_raises(Crython::CrythonError) { Crython.eval("1 / 0") }
          error.python_error.try(&.type_name).should eq("ZeroDivisionError")
        end
      end
      threads.each(&.join)
      Crython.eval("__crython_thread_counter").to_i64.should eq(4)
      Crython.err_occurred?.should be_false
    end
  end

  it "releases deferred Python references at the next Python boundary" do
    with_crython do
      Crython.exec("__crython_release_target = object()")
      begin
        main = Crython.import("__main__")
        node = Crython.with_gil do
          target = Crython::LibPython.object_get_attr_string(main.to_unsafe, "__crython_release_target".to_unsafe)
          target.null?.should be_false
          release_node = Crython::LibCrythonRuntime.release_node_new(target)
          if release_node.null?
            Crython::LibPython.decref(target)
            fail "could not allocate a Python reference release node"
          end
          release_node
        end

        # Keep a reference in Python and measure the one released by Crython.
        refcount = "__import__('sys').getrefcount(__crython_release_target)"
        before = begin
          Crython.eval(refcount).to_i64
        ensure
          Crython::LibCrythonRuntime.release_node_enqueue(node)
        end
        Crython.eval(refcount).to_i64.should eq(before - 1)
      ensure
        Crython.exec("del __crython_release_target")
      end
    end
  end

  it "rejects a different executable and an externally initialized interpreter in child processes" do
    project_root = File.expand_path("..", __DIR__)
    children = ["before", "normal", "different", "external"]
    children << "venv" if ENV["CRYTHON_TEST_VENV"]?
    child = File.tempfile("crython-init-spec", "")
    child.close
    begin
      build_log = IO::Memory.new
      build = Process.run("crystal", ["build", "spec/initialization_child.cr", "-o", child.path], output: build_log, error: build_log, chdir: project_root)
      build.success?.should be_true, build_log.to_s

      children.each do |code|
        output = IO::Memory.new
        error = IO::Memory.new
        status = Process.run(child.path, [code], output: output, error: error, chdir: project_root)
        status.success?.should be_true, output.to_s + error.to_s
      end
    ensure
      File.delete?(child.path)
    end
  end
  it "keeps internal optional-operation and display exceptions structured and clears Python state" do
    with_crython do
      Crython.exec(<<-PYTHON
        import sys
        class CrythonFailingFinder:
            def find_spec(self, fullname, path=None, target=None):
                if fullname == "__crython_internal_import_failure":
                    raise RuntimeError("import body failure")
        sys.meta_path.insert(0, CrythonFailingFinder())
        class CrythonFailingProperty:
            @property
            def value(self):
                raise RuntimeError("property failure")
        def __crython_failing_call():
            raise RuntimeError("call failure")
        class CrythonFailingDisplay:
            def __str__(self):
                raise RuntimeError("display failure")
            def __repr__(self):
                raise RuntimeError("representation failure")
        __crython_property = CrythonFailingProperty()
        __crython_display = CrythonFailingDisplay()
        PYTHON
      )
      import_error = expect_raises(Crython::ImportError) { Crython.import?("__crython_internal_import_failure") }
      import_error.python_error.as(Crython::PythonErrorInfo).type_name.should eq("RuntimeError")
      main = Crython.import("__main__")
      property_error = expect_raises(Crython::AttributeError) { main.attr("__crython_property").attr?("value") }
      property_error.python_error.as(Crython::PythonErrorInfo).message.should contain("property failure")
      call_error = expect_raises(Crython::CallError) { main.call?("__crython_failing_call") }
      call_error.python_error.as(Crython::PythonErrorInfo).message.should contain("call failure")
      display_error = expect_raises(Crython::CrythonError) { main.attr("__crython_display").to_s }
      display_error.python_error.as(Crython::PythonErrorInfo).message.should contain("display failure")
      repr_error = expect_raises(Crython::ValueError) { main.attr("__crython_display").inspect }
      repr_error.python_error.as(Crython::PythonErrorInfo).message.should contain("representation failure")
      encoding_error = expect_raises(Crython::ValueError) { String.new(Crython.eval("'\\ud800'")) }
      encoding_error.python_error.as(Crython::PythonErrorInfo).type_name.should eq("UnicodeEncodeError")
      Crython.err_occurred?.should be_false
      Crython.eval("6 * 7").to_i64.should eq(42)
    end
  end

  it "converts Python container subclasses, empty containers, and numeric boundaries" do
    with_crython do
      Crython.exec("class CrythonList(list):\n    pass\nclass CrythonTuple(tuple):\n    pass\nclass CrythonDict(dict):\n    pass")
      main = Crython.import("__main__")
      main.call("CrythonList", [1].to_py).to_cr.as(Array(Crython::PyObject)).size.should eq(1)
      main.call("CrythonTuple", [1].to_py).to_cr.as(Array(Crython::PyObject)).size.should eq(1)
      main.call("CrythonDict", {"a" => 1}.to_py).to_cr.as(Hash(Crython::PyObject, Crython::PyObject)).size.should eq(1)
      Crython.eval("[]").to_cr.as(Array(Crython::PyObject)).size.should eq(0)
      Crython.eval("()").to_cr.as(Array(Crython::PyObject)).size.should eq(0)
      Crython.eval("{}").to_cr.as(Hash(Crython::PyObject, Crython::PyObject)).size.should eq(0)
      Crython.eval("-1").to_i64.should eq(-1)
      expect_raises(Crython::ValueError, /overflow/) { Crython.eval("2**63").to_i64 }
      Crython.err_occurred?.should be_false
    end
  end
end
