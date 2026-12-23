require "json"

python = ENV["CRYTHON_PYTHON"]?.presence || Process.find_executable("python") || Process.find_executable("python3")
unless python
  abort "Crython could not find python or python3 on PATH. Set CRYTHON_PYTHON to a CPython 3.12+ executable."
end

output = IO::Memory.new
error = IO::Memory.new
begin
  status = Process.run(python, ["-I", "-c", <<-'PYTHON'], output: output, error: error)
    import json
    import pathlib
    import shlex
    import sys
    import sysconfig

    def fail(message):
        sys.exit(f"{sys.executable} ({sys.implementation.name} {sys.version.split()[0]}): {message}")

    if sys.implementation.name != "cpython" or sys.version_info < (3, 12):
        fail("Crython requires CPython 3.12 or later")

    config = sysconfig.get_config_vars()
    paths = sysconfig.get_paths()
    includes = list(dict.fromkeys(pathlib.Path(paths[key]) for key in ("include", "platinclude") if paths.get(key)))
    for header in ("Python.h", "pyconfig.h"):
        if not any((directory / header).is_file() for directory in includes):
            fail(f"{header} was not found in {', '.join(map(str, includes)) or 'any configured include directory'}. "
                 "Install this Python's development headers.")

    candidates = []
    if framework := config.get("PYTHONFRAMEWORK"):
        candidates.append(pathlib.Path(sys.base_prefix, framework))
    if filename := config.get("LDLIBRARY"):
        candidates.extend(pathlib.Path(config[key], filename) for key in ("LIBDIR", "LIBPL") if config.get(key))
    library = next((path for path in candidates if path.is_file()), None)
    if library is None:
        fail(f"libpython was not found. Checked: {', '.join(map(str, candidates)) or 'no configured library paths'}. "
             "Install this Python's development library.")

    flags = [f"-I{directory}" for directory in includes]
    if library.suffix != ".a":
        rpaths = [library.parent]
        framework_dir = next((path for path in library.parents if path.suffix == ".framework"), None)
        if framework_dir:
            rpaths.append(framework_dir.parent)
        for path in rpaths:
            flags.extend(("-Xlinker", "-rpath", "-Xlinker", str(path)))
    flags.append(str(library))
    if library.suffix == ".a":
        for key in ("LIBS", "SYSLIBS"):
            flags.extend(shlex.split(config.get(key) or ""))

    print(json.dumps(dict(
        executable=sys.executable,
        version=sys.version.split()[0],
        library=str(library),
        flags=flags,
    )))
    PYTHON
rescue ex : IO::Error
  abort "Crython could not run #{python.inspect}: #{ex.message}. Check CRYTHON_PYTHON or PATH."
end

unless status.success?
  abort "Crython could not configure Python from #{python.inspect}: #{error.to_s.strip}\n" \
        "Set CRYTHON_PYTHON to a CPython 3.12+ executable with its development files installed."
end

config = JSON.parse(output.to_s)
executable = config["executable"].as_s
version = config["version"].as_s
library = config["library"].as_s
flags = [File.join(ARGV[0], "crython_runtime.c"), "-std=c11"] + config["flags"].as_a.map(&.as_s)

puts <<-CRYSTAL
  @[Link(ldflags: #{Process.quote(flags).inspect})]
  lib Crython::LibCrythonRuntime
  end

  module Crython
    private module BuildPython
      CONFIG = {executable: #{executable.inspect}, version: #{version.inspect}, library: #{library.inspect}}
    end
  end
  CRYSTAL
