# Crython

[![test](https://github.com/kojix2/crython/actions/workflows/test.yml/badge.svg)](https://github.com/kojix2/crython/actions/workflows/test.yml)
[![Lines of Code](https://img.shields.io/endpoint?url=https%3A%2F%2Ftokei.kojix2.net%2Fbadge%2Fgithub%2Fkojix2%2Fcrython%2Flines)](https://tokei.kojix2.net/github/kojix2/crython)

💎 🐍
Crystal meets Python!

## Overview

Crython is a tool that lets you use [Python](https://github.com/python/cpython) libraries in [Crystal](https://github.com/crystal-lang/crystal), a programming language. It provides seamless integration between Crystal and Python, allowing you to leverage Python's ecosystem while enjoying Crystal language.

## Installation

- Install CPython 3.12 or later with its development headers and library. CPython 3.14 is the primary test target.

Add this to your dependencies:

```yaml
dependencies:
  crython:
    github: kojix2/crython
```

## Quick Start

Use this when integrating Crython into your own Crystal app

Create `src/main.cr`.

```cr
require "crython"

Crython.init
Crython.exec("x = 40 + 2")
puts Crython.eval("x").to_cr  # 42
```

Install dependencies, build, and run the app.

```bash
shards install
crystal build src/main.cr -o app
./app
```

## Selecting Python

Crython checks `PATH` for `python` at build time and falls back to `python3` if needed. The selected Python supplies the headers and library for the build. `Crython.init` defaults to the same executable to find the standard library and installed packages.

Activate a virtual environment before building to select it through `PATH`, or set `CRYTHON_PYTHON` to an executable for a specific build.

```bash
CRYTHON_PYTHON=/path/to/venv/bin/python crystal build src/main.cr -o app
```

Use `Crython.build_python` to inspect the chosen executable, version, and library without initializing Python.

```cr
pp Crython.build_python
```

In the Crython repository, `make doctor` shows the build selection and the initialized runtime. Pass the same `CRYTHON_PYTHON` setting to `make doctor` to inspect an explicit selection. `CRYTHON_DEBUG=1` also logs the runtime executable and linked library at initialization.

For complex numbers, also add:

```cr
require "complex"
```

## Basic Usage

### Runtime Lifecycle

- Crython initializes one embedded Python runtime per process and reuses it until process exit.
- Call `Crython.init` once before using the library. To select a different environment at runtime, pass `python_executable: "/path/to/python"` for a Python compatible with the linked CPython library.
- Crython initializes Python and runs Python operations on a dedicated OS thread. Call `Crython.init`, `Crython.eval`, or `PyObject` methods from any Crystal thread or fiber. Calls are synchronous and Python operations are serialized on the worker.
- For low-level `LibPython` calls, keep Python pointer access and related operations inside one `Crython.with_gil` block. Keep waits for other Python requests outside the block so the worker can handle them.
- Python libraries with their own process-main-thread requirement, such as GUI backends that require it, need a different integration; Crython's Python thread is dedicated to the embedded runtime.
- Python globals, imported modules, and definitions persist across calls. Crython does not support interpreter finalization or reinitialization.

`session` was deliberately removed. CPython exposes finalization APIs, but an embedding library cannot safely promise that `Py_Finalize*` followed by reinitialization will reset every extension module, Python-owned resource, or live `PyObject` wrapper. A per-block `session` would therefore either falsely imply that it resets Python or leave state alive across its boundary. Crython instead exposes the honest lifecycle: initialize once, reuse one interpreter for the process, and treat Python globals as process-lifetime state.

### Importing a Python Module

Import a Python module

```cr
np = Crython.import("numpy")
```

Use the module

```cr
array = np.array([1, 2, 3])
result = array * 2
puts result  # [2 4 6]
```

### Embedding Python Code

```cr
Crython.init
# Execute Python statements
Crython.exec("print('Hello from Python!')")

# Multiple lines of Python statements
Crython.exec(<<-PYTHON)
  print('Hello from Python!')
PYTHON

# Evaluate a Python expression and get a PyObject back
value = Crython.eval("1 + 2")
puts value.to_cr # 3

# Import modules and use them
np = Crython.import("numpy")
array = np.array([1, 2, 3])
puts array
```

Crython does not expose session finalization or reset.

### Type Conversion

#### Crystal to Python

Convert Crystal objects to Python objects using the `to_py` method:

```cr
42.to_py                    # Python int
3.14.to_py                  # Python float
"hello".to_py               # Python str
[1, 2, 3].to_py             # Python list
{"a" => 1, "b" => 2}.to_py  # Python dict
true.to_py                  # Python bool
nil.to_py                   # Python None
Complex.new(1, 2).to_py     # Python complex
```

#### Python to Crystal

Convert Python objects to Crystal objects using the `to_cr` method:

```cr
py_int = 42.to_py
py_int.to_cr                         # Int64: 42
```

```cr
py_float = 3.14.to_py
py_float.to_cr                       # Float64: 3.14
```

```cr
py_str = "hello".to_py
py_str.to_cr                         # String: "hello"
```

```cr
py_list = [1, 2, 3].to_py
py_list.to_cr                        # Array(PyObject)
```

```cr
py_dict = {"a" => 1, "b" => 2}.to_py
py_dict.to_cr                        # Hash(PyObject, PyObject)
```

```cr
py_bool = true.to_py
py_bool.to_cr                        # Bool: true
py_bool.to_bool                      # Bool: true
```

`to_bool` extracts a Python `bool`. `to_b` is an alias. For Python's truth-value
rules, use `truthy?` in conditions such as `if py_object.truthy?`. For example,
`0.to_py.truthy?` and `Crython.eval("[]").truthy?` both return `false`.

```cr
py_none = nil.to_py
py_none.to_cr                        # Nil: nil
```

```cr
py_complex = Complex.new(1, 2).to_py
py_complex.to_cr                     # Complex: 1+2i
```

You can also convert Python objects to specific Crystal types:

```cr
py_list = [1, 2, 3].to_py
Array(Int32).new(py_list)            # Array(Int32): [1, 2, 3]
```

```cr
py_dict = {"a" => 1, "b" => 2}.to_py
Hash(String, Int32).new(py_dict)     # Hash(String, Int32): {"a" => 1, "b" => 2}
```

#### Binary data

```cr
data = Bytes[0x41, 0x00, 0xFF]
py_bytes = data.to_py            # Python b'A\x00\xff'
py_bytes.to_bytes                # Crystal Bytes
py_bytes.to_cr                   # Crystal Bytes
Bytes.new(py_bytes)              # Crystal Bytes
```

Both directions copy the data by length, preserving all byte values, including
embedded zeros. Use Python `bytes` for this conversion.

#### Arbitrary-precision integers

```cr
require "crython/big"

Crython.init
value = Crython.eval("2**200").to_big_i  # Crystal BigInt
value.to_py                             # Python int
```

`require "crython/big"` loads Crython and Crystal's `big` library. Use `to_big_i`
or `BigInt.new(py_int)` for arbitrary-precision conversion. The default `to_cr`
conversion still returns `Int64` for Python integers in its range.

#### Integer ranges

```cr
(1..3).to_py                         # Python range(1, 4)
(1...3).to_py                        # Python range(1, 3)
Crython.eval("range(-2, 3)").to_range # -2_i64...3_i64
Crython.eval("range(4, 4)").to_cr    # 4_i64...4_i64 (empty)
```

Crystal ranges must have two primitive integer endpoints. Python ranges must have
a step of `1` and fit in a `Range(Int64, Int64)`. A Python stop of `Int64::MAX + 1`
becomes an inclusive Crystal endpoint of `Int64::MAX`. Both conversions preserve
the sequence without allocating an array.

### Working with Python Objects

Call methods on Python objects

```cr
py_str = "hello".to_py
py_str.upper.to_cr  # "HELLO"
```

Access attributes

```cr
np = Crython.import("numpy")
version = np.attr("__version__").to_cr
puts "NumPy version: #{version}"
```

Call methods with arguments

```cr
math = Crython.import("math")
result = math.pow(2, 3).to_cr
puts "2^3 = #{result}"  # 8.0
```

Call methods with keyword arguments

```cr
plt = Crython.import("matplotlib.pyplot")
plt.plot([1, 2, 3], [4, 5, 6], color: "red", marker: "o")
```

## Advanced Usage

### Tips

- Use `obj.call("Abc")` to call a Python attribute whose name is not a valid Crystal method name.
- Use `obj.call("Abc", arg1, arg2)` to call it with positional arguments.
- Use `obj.invoke(...)` to call a callable returned by `attr`.
- Prefer `call()` for uppercase Python attribute names such as class constructors: `collections.call("Counter", data)`.
- Keep `obj.method_name(...)` for simple lowercase methods like `math.sqrt(16.0)`.
- Use `"-".to_py.attr("join")` to get a function attribute.
- Use `Crython.slice_full` instead of `:`.
- Use `import?`, `attr?`, `call?` when a requested module or attribute may be absent. They return `nil` only for that absence; errors raised inside imports, properties, or callables still propagate.

```cr
math = Crython.import?("math")
pi = math.try &.attr?("pi")
pow = math.try &.call?("pow", 2, 3)

collections = Crython.import("collections")
counter = collections.call("Counter", [1, 2, 1, 3].to_py)
```

### Error Handling

`eval` and `exec` have different roles:

- `Crython.eval("...")`: evaluates a Python expression and returns a `PyObject`.
- `Crython.exec("...")`: executes Python statements and returns `Nil`.

If you pass statements to `eval`, Crython raises an error with guidance to use `exec`.
Python-originated failures expose `CrythonError#python_error`, including the Python exception type, message, and formatted traceback.

The snippets below assume Crython has already been initialized.

```cr
begin
  Crython.eval("1 / 0")
rescue error : Crython::CrythonError
  if details = error.python_error
    puts details.type_name # ZeroDivisionError
    puts details.traceback
  end
end
```

```cr
begin
  # Expression evaluation error
  Crython.eval("1/0")
rescue ex
  puts "Python error: #{ex.message}"
end
```

```cr
# Statement execution
Crython.exec("x = 40 + 2")

# Expression evaluation (returns PyObject)
answer = Crython.eval("x")
puts answer.to_cr  # 42
```

```cr
begin
  # This is a statement, so eval raises and suggests exec
  Crython.eval("x = 10")
rescue ex
  puts ex.message
  # => ... Use Crython.exec for statements
end
```

## Testing

You can run tests either directly or via `make`.

Run the specs with Crystal directly.

```bash
crystal spec
```

Or use `make` as a shortcut:

```bash
make test
```

Or with uv:

```bash
uv run make test
```

Enable Crython debug logs on demand:

```bash
make test CRYTHON_DEBUG=1
```

```bash
uv run make test CRYTHON_DEBUG=1
```

## Examples

For more examples, check the [examples](examples) folder. To build all examples, use:

```
make examples
```

Then run:

```
./bin/hello
```

### NumPy Example

```cr
Crython.init
np = Crython.import("numpy")

x1 = np.array([1, 2, 3])
x2 = np.array([4, 5, 6])

y = x1 + x2
puts "#{x1} + #{x2} = #{y}"  # [1 2 3] + [4 5 6] = [5 7 9]
```

### Matplotlib Example

```cr
Crython.init
plt = Crython.import("matplotlib.pyplot")

# Create data
x = [1, 2, 3, 4, 5]
y = [1, 4, 9, 16, 25]

# Create plot
plt.plot(x, y, marker: "o", linestyle: "--")
plt.title("Square Numbers")
plt.xlabel("Number")
plt.ylabel("Square")

# Show plot
plt.show
```

## Known Limitations

- Symbol conversion: Crystal cannot create Symbols at runtime, so Python strings cannot be converted to Crystal Symbols.
- Union types: Converting Python collections with mixed types to Crystal collections with union types is not fully supported.

## Troubleshooting

### Python development files are missing

The build error reports the selected Python and the paths searched for its development files. Install the headers and library for that Python, or select a different installation with `CRYTHON_PYTHON`.

### Running a binary on another machine

The executable uses the CPython library and environment selected at build time. Rebuild it in the destination environment, or deploy a compatible Python library and environment with the executable and configure the target loader and `Crython.init` for those paths.

## Contributing

Fork ➔ Edit ➔ Commit ➔ Pull Request

## LICENSE

[MIT](LICENSE)

## Credits

[Romain Franceschini](https://github.com/RomainFranceschini) - The original creator of the Crython project
