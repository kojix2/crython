module Crython
  PY_SINGLE_INPUT = 256
  PY_FILE_INPUT   = 257
  PY_EVAL_INPUT   = 258

  def self.debug_enabled? : Bool
    ENV["CRYTHON_DEBUG"]? == "1"
  end

  class InitializationError < CrythonError
  end

  @@python_thread : PythonThread? = nil
  @@python_thread_mutex = Thread::Mutex.new
  @@python_executable = Atomic(String?).new(nil)

  # Runs the block on Crython's Python thread with the GIL held.
  def self.with_gil(&block : -> T) : T forall T
    unless initialized?
      raise InitializationError.new("Crython.init must be called before using Python")
    end

    python_thread.call do
      state = LibPython.gil_state_ensure
      begin
        LibCrythonRuntime.release_node_drain
        block.call
      ensure
        LibCrythonRuntime.release_node_drain
        LibPython.gil_state_release(state)
      end
    end
  end

  def self.debug_log(message : String) : Nil
    STDERR.puts("[crython][debug] #{message}") if debug_enabled?
  end

  # The executable, version, and library selected at build time.
  def self.build_python : NamedTuple(executable: String, version: String, library: String)
    BuildPython::CONFIG
  end

  # Initialize CPython once for this process. Attaching to an interpreter
  # initialized by another library is deliberately unsupported.
  def self.init(python_executable : String? = nil) : Nil
    executable = python_executable || build_python[:executable]
    python_thread.call do
      if current_executable = @@python_executable.get
        next if current_executable == executable
        raise InitializationError.new("Crython is already initialized with a different python_executable")
      end

      if LibPython.is_initialized != 0
        raise InitializationError.new("Python was initialized outside Crython; attaching to it is unsupported")
      end

      error_message = Pointer(LibC::Char).null
      if LibCrythonRuntime.initialize(executable.to_unsafe, pointerof(error_message)) != 0
        message = error_message.null? ? "unknown PyConfig initialization failure" : String.new(error_message)
        LibCrythonRuntime.free_string(error_message) unless error_message.null?
        raise InitializationError.new("Python initialization failed: #{message}")
      end

      LibPython.eval_save_thread
      @@python_executable.set(executable)
      debug_log("init:python runtime initialized executable=#{executable} libpython=#{build_python[:library]}")
    end
  end

  # Whether the Crython-managed CPython runtime is available.
  def self.initialized? : Bool
    !@@python_executable.get.nil?
  end

  # Information about the linked CPython library.
  def self.python_version : String
    python_thread.call { String.new(LibPython.get_version) }
  end

  def self.python_build_info : String
    python_thread.call { String.new(LibPython.get_build_info) }
  end

  def self.python_compiler : String
    python_thread.call { String.new(LibPython.get_compiler) }
  end

  def self.eval_preview(code : String) : String
    preview = code.size > 120 ? "#{code[0, 120]}..." : code
    preview.gsub('\n', "\\n").gsub('\r', "\\r")
  end

  # Get a new reference to Python None without using varargs APIs.
  def self.none_newref : LibPython::PyObject
    with_gil do
      builtins = LibPython.import("builtins")
      if builtins.null?
        error_info = extract_python_error
        raise ImportError.new("builtins", error_info)
      end

      begin
        none_obj = LibPython.object_get_attr_string(builtins, "None".to_unsafe)
        if none_obj.null?
          error_info = extract_python_error
          raise AttributeError.new("builtins", "None", error_info)
        end
        none_obj
      ensure
        LibPython.decref(builtins)
      end
    end
  end

  # Execute Python statements in the shared __main__ namespace.
  def self.exec(code : String) : Nil
    with_gil do
      debug_log("exec:start bytes=#{code.bytesize} preview=#{eval_preview(code)}")
      result = execute_code(code, PY_FILE_INPUT, "<crython-exec>", "executing Python code")
      LibPython.decref(result)
      debug_log("exec:done")
    end
  end

  # Evaluate a Python expression in the shared __main__ namespace.
  def self.eval(code : String) : PyObject
    with_gil do
      debug_log("eval:start bytes=#{code.bytesize} preview=#{eval_preview(code)}")
      result = PyObject.from_owned(execute_code(code, PY_EVAL_INPUT, "<crython-eval>", "evaluating Python expression", " (Use Crython.exec for statements)"))
      debug_log("eval:done")
      result
    end
  end

  private def self.execute_code(code : String, input_mode : Int32, filename : String, operation : String, syntax_hint : String? = nil) : LibPython::PyObject
    code_obj = LibPython.compile_string(code.to_unsafe, filename.to_unsafe, input_mode)
    if code_obj.null?
      python_error = capture_python_error
      error_info = python_error.try &.to_s
      message = "Error #{operation}#{error_info ? " - #{error_info}" : ""}"
      message += syntax_hint.not_nil! if syntax_hint && error_info && error_info.includes?("SyntaxError")
      raise CrythonError.new(message, python_error)
    end

    begin
      main_mod = LibPython.import("__main__")
      if main_mod.null?
        raise ImportError.new("__main__", extract_python_error)
      end

      begin
        main_dict = LibPython.object_get_attr_string(main_mod, "__dict__".to_unsafe)
        if main_dict.null?
          raise AttributeError.new("__main__", "__dict__", extract_python_error)
        end

        begin
          value = LibPython.eval_eval_code(code_obj, main_dict, main_dict)
          if value.null?
            python_error = capture_python_error
            raise CrythonError.new("Error #{operation}#{python_error ? " - #{python_error}" : ""}", python_error)
          end
          value
        ensure
          LibPython.decref(main_dict)
        end
      ensure
        LibPython.decref(main_mod)
      end
    ensure
      LibPython.decref(code_obj)
    end
  end

  private def self.python_thread : PythonThread
    @@python_thread_mutex.synchronize { @@python_thread ||= PythonThread.new }
  end
end
