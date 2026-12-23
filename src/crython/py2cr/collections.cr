module Crython
  module Py2Cr
    # Convert a Python list or tuple to a Crystal Array.
    def self.to_array(pyobject : PyObject, element_type : T.class) : Array(T) forall T
      Crython.with_gil do
        items = if LibCrythonRuntime.list_check(pyobject.raw) != 0
                  sequence_items(pyobject, tuple: false)
                elsif LibCrythonRuntime.tuple_check(pyobject.raw) != 0
                  sequence_items(pyobject, tuple: true)
                else
                  raise TypeError.new(pyobject.get_type_name, "Array", "Expected Python list or tuple")
                end
        items.map { |item| element_type.new(item) }
      end
    end

    # Convert a Python tuple to a Crystal Tuple with the requested element types.
    def self.to_tuple(pyobject : PyObject, *element_types : *T) : Tuple forall T
      Crython.with_gil do
        items = to_tuple_items(pyobject)
        if items.size != element_types.size
          raise ValueError.new("Tuple size mismatch: Python tuple has #{items.size} elements, but expected #{element_types.size}")
        end

        {% begin %}
          Tuple.new(
            {% for index in 0...T.size %}
              element_types[{{ index }}].new(items[{{ index }}]),
            {% end %}
          )
        {% end %}
      end
    end

    # Convert a Python dict to a Crystal Hash with the requested key and value types.
    def self.to_hash(pyobject : PyObject, key_type : K.class, value_type : V.class) : Hash(K, V) forall K, V
      convert_dict(pyobject) { |key, value| {key_type.new(key), value_type.new(value)} }
    end

    def self.to_list_items(pyobject : PyObject) : Array(PyObject)
      Crython.with_gil do
        if LibCrythonRuntime.list_check(pyobject.raw) == 0
          raise TypeError.new(pyobject.get_type_name, "Array", "Expected Python list")
        end
        sequence_items(pyobject, tuple: false)
      end
    end

    def self.to_tuple_items(pyobject : PyObject) : Array(PyObject)
      Crython.with_gil do
        if LibCrythonRuntime.tuple_check(pyobject.raw) == 0
          raise TypeError.new(pyobject.get_type_name, "Tuple", "Expected Python tuple")
        end
        sequence_items(pyobject, tuple: true)
      end
    end

    def self.to_dict_items(pyobject : PyObject) : Hash(PyObject, PyObject)
      convert_dict(pyobject) { |key, value| {key, value} }
    end

    # Keep the original items alive while their conversions may run Python code.
    private def self.sequence_items(pyobject : PyObject, *, tuple : Bool) : Array(PyObject)
      raw = pyobject.raw
      size = tuple ? LibPython.tuple_size(raw) : LibPython.list_size(raw)
      Array(PyObject).new(size) do |index|
        item = tuple ? LibPython.tuple_get_item(raw, index) : LibPython.list_get_item(raw, index)
        if item.null?
          error = Crython.capture_python_error
          raise ValueError.new("Failed to read Python sequence item at index #{index}: #{error}", error)
        end
        own_collection_item(item)
      end
    end

    private def self.convert_dict(pyobject : PyObject, &convert : PyObject, PyObject -> Tuple(K, V)) : Hash(K, V) forall K, V
      Crython.with_gil do
        if LibCrythonRuntime.dict_check(pyobject.raw) == 0
          raise TypeError.new(pyobject.get_type_name, "Hash", "Expected Python dict")
        end

        # Snapshot both keys and values before conversion can mutate the dictionary.
        items = LibPython.dict_items(pyobject.raw)
        if items.null?
          error = Crython.capture_python_error
          raise ValueError.new("Failed to get Python dict items: #{error}", error)
        end

        begin
          result = Hash(K, V).new
          LibPython.list_size(items).times do |index|
            pair = LibPython.list_get_item(items, index)
            key = own_collection_item(LibPython.tuple_get_item(pair, 0))
            value = own_collection_item(LibPython.tuple_get_item(pair, 1))
            converted_key, converted_value = convert.call(key, value)
            result[converted_key] = converted_value
          end
          result
        ensure
          LibPython.decref(items)
        end
      end
    end

    private def self.own_collection_item(item : LibPython::PyObject) : PyObject
      LibPython.incref(item)
      PyObject.from_owned(item)
    end
  end
end

class Crython::PyObject
  # Convert a Python list or tuple to a typed Crystal Array.
  def to_a(element_type : T.class) : Array(T) forall T
    Crython::Py2Cr.to_array(self, element_type)
  end

  # Convert a Python dict to a typed Crystal Hash.
  def to_h(key_type : K.class, value_type : V.class) : Hash(K, V) forall K, V
    Crython::Py2Cr.to_hash(self, key_type, value_type)
  end

  # Convert a Python list to a Crystal Array of Python objects.
  def to_list : Array(PyObject)
    Crython::Py2Cr.to_list_items(self)
  end

  # Convert a Python tuple to a Crystal Array of Python objects.
  def to_tuple : Array(PyObject)
    Crython::Py2Cr.to_tuple_items(self)
  end

  # Convert a Python dict to a Crystal Hash of Python objects.
  def to_dict : Hash(PyObject, PyObject)
    Crython::Py2Cr.to_dict_items(self)
  end
end
