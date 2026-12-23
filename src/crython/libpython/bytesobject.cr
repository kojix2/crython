module Crython
  lib LibPython
    fun bytes_from_string_and_size = PyBytes_FromStringAndSize(data : Char*, size : Py_ssize_t) : PyObject
    fun bytes_as_string_and_size = PyBytes_AsStringAndSize(object : PyObject, data : Char**, size : Py_ssize_t*) : Int
  end
end
