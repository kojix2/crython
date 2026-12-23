require "./pyobject/object_protocol"
require "./cr2py/string"

module Crython
  class PyObject
    include ObjectProtocol

    # A wrapper always owns exactly one strong Python reference.
    getter raw : LibPython::PyObject

    private def initialize(@raw : LibPython::PyObject, @release_node : Void*)
    end

    # Adopt a new reference returned by a CPython API.
    def self.from_owned(raw : LibPython::PyObject) : PyObject
      if raw.null?
        raise CrythonError.new("cannot wrap a null Python object")
      end
      node = LibCrythonRuntime.release_node_new(raw)
      if node.null?
        Crython.with_gil { LibPython.decref(raw) }
        raise CrythonError.new("cannot allocate Python reference release node")
      end
      new(raw, node)
    end

    # Promote a borrowed reference before its owner can be released.
    def self.from_borrowed(raw : LibPython::PyObject) : PyObject
      if raw.null?
        raise CrythonError.new("cannot wrap a null Python object")
      end
      Crython.with_gil { LibPython.incref(raw) }
      from_owned(raw)
    end

    def finalize
      LibCrythonRuntime.release_node_enqueue(@release_node)
    end

    # Convenience syntax for simple Python method calls.
    # For uppercase attribute names or other complex call sites, prefer
    # `obj.call("Name", ...)` because Crystal method syntax is stricter
    # than Python attribute syntax.
    macro method_missing(call)
      {% if call.name.ends_with?("=") %}
        def {{ call.name }}(value)
          __setattr__({{ call.name.stringify }}[0...-1], value.to_py)
        end
      {% else %}
        {% if call.name.stringify =~ /^[A-Z]/ %}
          {% raise "Uppercase Python attributes must use call(\"Name\", ...). Example: obj.call(\"Counter\", args...)" %}
        {% end %}
        def {{ call.name }}(*args, **kwargs)
          call({{ call.name.stringify }}, *args, **kwargs)
        end
      {% end %}
    end

    # Reliable public API for Python attribute lookup and invocation.
    # Use this when the Python attribute name is not a natural Crystal
    # method name, such as class constructors like `Counter`.
    def call(call : (String | Symbol), *args, **kwargs) : PyObject
      Crython.with_gil do
        attr = LibPython.object_get_attr_string(@raw, call.to_s.to_unsafe)
        if attr.null?
          python_error = Crython.capture_python_error
          raise AttributeError.new("object", call.to_s, python_error.try(&.to_s), python_error)
        end

        begin
          # Keep the historical zero-argument behaviour: a non-callable
          # attribute is returned rather than invoked.
          result = if args.empty? && kwargs.empty? && LibPython.object_is_callable(attr) == 0
                     attr
                   else
                     invoke_raw(attr, call.to_s, args, kwargs)
                   end
          attr = Pointer(Void).null.as(LibPython::PyObject) if result == attr
          PyObject.from_owned(result)
        ensure
          LibPython.decref(attr) unless attr.null?
        end
      end
    end

    # Invoke this object itself when it is callable.
    def invoke(*args, **kwargs) : PyObject
      Crython.with_gil do
        PyObject.from_owned(invoke_raw(@raw, "callable", args, kwargs))
      end
    end

    def call?(call : (String | Symbol), *args, **kwargs) : PyObject?
      call(call, *args, **kwargs)
    rescue error : AttributeError
      python_error = error.python_error
      return if python_error && python_error.type_name == "AttributeError" && python_error.name == call.to_s
      raise error
    end

    private def invoke_raw(callable : LibPython::PyObject, name : String, args, kwargs) : LibPython::PyObject
      args_tuple = build_tuple(args) do
        CallError.new(name, "Error building args tuple - #{Crython.extract_python_error}")
      end
      kwargs_dict = build_kwargs_dict(kwargs, name)
      begin
        result = LibPython.object_call(callable, args_tuple, kwargs_dict)
        if result.null?
          python_error = Crython.capture_python_error
          raise CallError.new(name, python_error.try(&.to_s), python_error)
        end
        result
      ensure
        LibPython.decref(args_tuple)
        LibPython.decref(kwargs_dict) unless kwargs_dict.null?
      end
    end

    private def as_py_object(value) : PyObject
      value.is_a?(PyObject) ? value : value.to_py
    end

    private def build_tuple(items, &error : -> CrythonError) : LibPython::PyObject
      tuple = LibPython.tuple_new(items.size)
      raise error.call if tuple.null?

      complete = false
      begin
        items.each_with_index do |item, index|
          value = as_py_object(item)
          value_raw = value.to_unsafe
          LibPython.incref(value_raw)

          # PyTuple_SetItem steals this reference even when it fails.
          raise error.call if LibPython.tuple_set_item(tuple, index, value_raw) < 0
        end
        complete = true
        tuple
      ensure
        LibPython.decref(tuple) unless complete
      end
    end

    private def build_kwargs_dict(kwargs, name : String) : LibPython::PyObject
      return Pointer(Void).null.as(LibPython::PyObject) if kwargs.empty?

      dict = LibPython.dict_new
      if dict.null?
        error_info = Crython.extract_python_error
        raise CallError.new(name, "Error building kwargs dict - #{error_info}")
      end

      complete = false
      begin
        kwargs.each do |key_name, value|
          key_string = key_name.to_s
          key = LibPython.unicode_from_string_and_size(key_string.to_unsafe, key_string.bytesize)
          if key.null?
            error_info = Crython.extract_python_error
            raise CallError.new(name, "Error building kwargs dict - #{error_info}")
          end

          begin
            value_py = as_py_object(value)
            if LibPython.dict_set_item(dict, key, value_py.to_unsafe) < 0
              error_info = Crython.extract_python_error
              raise CallError.new(name, "Error building kwargs dict - #{error_info}")
            end
          ensure
            LibPython.decref(key)
          end
        end
        complete = true
        dict
      ensure
        LibPython.decref(dict) unless complete
      end
    end

    def [](*key) : PyObject
      Crython.with_gil do
        ptr = if key.size <= 1
                py_key = as_py_object(key.first?)
                LibPython.object_get_item(@raw, py_key.to_unsafe)
              else
                key_tuple = build_tuple(key) do
                  ItemError.new("Error building key tuple - #{Crython.extract_python_error}")
                end
                begin
                  LibPython.object_get_item(@raw, key_tuple)
                ensure
                  LibPython.decref(key_tuple)
                end
              end

        if ptr.null?
          python_error = Crython.capture_python_error
          raise ItemError.new(python_error.try(&.to_s), python_error)
        end
        PyObject.from_owned(ptr)
      end
    end

    def []=(key, value) : Nil
      Crython.with_gil do
        py_key = as_py_object(key)
        py_value = as_py_object(value)
        if LibPython.object_set_item(@raw, py_key.to_unsafe, py_value.to_unsafe) < 0
          python_error = Crython.capture_python_error
          raise ItemError.new(python_error.try(&.to_s), python_error)
        end
      end
    end

    {% for op, method in {
                           "+"  => "__add__",
                           "-"  => "__sub__",
                           "*"  => "__mul__",
                           "/"  => "__truediv__",
                           "//" => "__floordiv__",
                           "%"  => "__mod__",
                           "**" => "__pow__",
                           "<"  => "__lt__",
                           "<=" => "__le__",
                           ">"  => "__gt__",
                           ">=" => "__ge__",
                           "==" => "__eq__",
                           "!=" => "__ne__",
                         } %}

      def {{ op.id }}(other : PyObject) : PyObject
        {{ method.id }}(other)
      end

      def {{ op.id }}(other) : PyObject
        {{ method.id }}(other.to_py)
      end

    {% end %}

    def to_s(io) : Nil
      string = python_display(ValueError, "Failed to convert Python object to string", "Failed to convert Python string to UTF-8") do
        LibPython.object_str(@raw)
      end
      io.print string
    end

    def to_s(io : IO) : Nil
      string = python_display(CrythonError, "Error converting Python object to string") do
        LibPython.object_str(@raw)
      end
      io.print string
    end

    def inspect(io) : Nil
      string = python_display(ValueError, "Failed to get Python object representation", "Failed to convert Python string to UTF-8") do
        LibPython.object_repr(@raw)
      end
      io.print string
    end

    private def python_display(error_type : CrythonError.class, message : String, encoding_message : String = message, &render : -> LibPython::PyObject) : String
      Crython.with_gil do
        text = render.call
        if string = take_python_string(text)
          next string
        end

        error = Crython.capture_python_error
        detail = text.null? ? message : encoding_message
        detail += " - #{error}" if error
        raise error_type.new(detail, error)
      end
    end

    # Copy the text and release the owned Python reference while holding the GIL.
    private def take_python_string(text : LibPython::PyObject) : String?
      return if text.null?

      begin
        bytesize = uninitialized LibC::SSizeT
        ptr = LibPython.unicode_as_utf8_and_size(text, pointerof(bytesize))
        String.new(ptr, bytesize.to_i) unless ptr.null?
      ensure
        LibPython.decref(text)
      end
    end

    def to_py : PyObject
      self
    end
  end
end
