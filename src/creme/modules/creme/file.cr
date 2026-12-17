# ===========================================================================
# file module: R7RS port-based file I/O (FileLibrary) plus creme-only
# whole-file convenience helpers (FileExtra)
# ===========================================================================
#
# FileLibrary holds exactly the procedures R7RS's (scheme file) specifies —
# so (scheme file) (modules/scheme/file.cr) registers it directly and its
# export list is derived, no hand-maintained subset constant. FileExtra
# holds this project's non-standard whole-file conveniences
# (file-read/file-write/file-append/file-lines/file-size/current-directory);
# (creme file) registers BOTH, so it stays the richer superset.

module Creme::Builtins::FileLibrary
  extend self
  include Creme::BuiltinHelpers

  @[Creme::SchemeFn("file-exists?", min: 1, max: 1)]
  def file_exists_p(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeBool.of(File.exists?(file_str_arg(args[0], "file-exists?")))
  end

  @[Creme::SchemeFn("delete-file", min: 1, max: 1)]
  def delete_file(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    path = file_str_arg(args[0], "delete-file")
    raise SchemeFileError.new("delete-file: file not found: #{path}") unless File.exists?(path)
    begin
      File.delete(path)
    rescue ex : Exception
      raise SchemeFileError.new("delete-file: #{ex.message}")
    end
    NIL.as(SchemeValue)
  end

  @[Creme::SchemeFn("open-input-file", min: 1, max: 1)]
  def open_input_file(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    path = file_str_arg(args[0], "open-input-file")
    raise SchemeFileError.new("open-input-file: file not found: #{path}") unless File.exists?(path)
    SchemePort.new(File.open(path, "r"), true, false)
  end

  @[Creme::SchemeFn("open-output-file", min: 1, max: 1)]
  def open_output_file(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    path = file_str_arg(args[0], "open-output-file")
    SchemePort.new(File.open(path, "w"), false, true)
  end

  @[Creme::SchemeFn("open-binary-input-file", min: 1, max: 1)]
  def open_binary_input_file(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    path = file_str_arg(args[0], "open-binary-input-file")
    raise SchemeFileError.new("open-binary-input-file: file not found: #{path}") unless File.exists?(path)
    SchemePort.new(File.open(path, "rb"), true, false, true)
  end

  @[Creme::SchemeFn("open-binary-output-file", min: 1, max: 1)]
  def open_binary_output_file(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    path = file_str_arg(args[0], "open-binary-output-file")
    SchemePort.new(File.open(path, "wb"), false, true, true)
  end

  @[Creme::SchemeFn("call-with-input-file", min: 2, max: 2)]
  def call_with_input_file(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    path = file_str_arg(args[0], "call-with-input-file")
    raise SchemeFileError.new("call-with-input-file: file not found: #{path}") unless File.exists?(path)
    proc = args[1]
    File.open(path, "r") do |io|
      port = SchemePort.new(io, true, false)
      result = interp.apply(proc, [port.as(SchemeValue)])
      port.closed = true
      result
    end
  end

  @[Creme::SchemeFn("call-with-output-file", min: 2, max: 2)]
  def call_with_output_file(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    path = file_str_arg(args[0], "call-with-output-file")
    proc = args[1]
    File.open(path, "w") do |io|
      port = SchemePort.new(io, false, true)
      result = interp.apply(proc, [port.as(SchemeValue)])
      port.closed = true
      result
    end
  end

  @[Creme::SchemeFn("with-input-from-file", min: 2, max: 2)]
  def with_input_from_file(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    path = file_str_arg(args[0], "with-input-from-file")
    raise SchemeFileError.new("with-input-from-file: file not found: #{path}") unless File.exists?(path)
    thunk = args[1]
    previous = interp.stdin
    File.open(path, "r") do |io|
      interp.stdin = io
      begin
        interp.apply(thunk, [] of SchemeValue)
      ensure
        interp.stdin = previous
      end
    end
  end

  @[Creme::SchemeFn("with-output-to-file", min: 2, max: 2)]
  def with_output_to_file(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    path = file_str_arg(args[0], "with-output-to-file")
    thunk = args[1]
    previous = interp.stdout
    File.open(path, "w") do |io|
      interp.stdout = io
      begin
        interp.apply(thunk, [] of SchemeValue)
      ensure
        interp.stdout = previous
      end
    end
  end

  private def file_str_arg(v : SchemeValue, who : String) : String
    raise SchemeRuntimeError.new("#{who}: expected string, got #{v.write_string}") unless v.is_a?(SchemeStr)
    v.value
  end
end

# creme-only whole-file conveniences, beyond R7RS's (scheme file) contract.
module Creme::Builtins::FileExtra
  extend self
  include Creme::BuiltinHelpers

  @[Creme::SchemeFn("file-read", min: 1, max: 1)]
  def file_read(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    path = file_str_arg(args[0], "file-read")
    raise SchemeFileError.new("file-read: file not found: #{path}") unless File.exists?(path)
    SchemeStr.new(File.read(path))
  rescue ex : Exception
    raise SchemeFileError.new("file-read: #{ex.message}")
  end

  @[Creme::SchemeFn("file-write", min: 2, max: 2)]
  def file_write(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    path = file_str_arg(args[0], "file-write")
    content = file_str_arg(args[1], "file-write")
    begin
      File.write(path, content)
    rescue ex : Exception
      raise SchemeFileError.new("file-write: #{ex.message}")
    end
    NIL.as(SchemeValue)
  end

  # (rename-file from to) -> unspecified. Moves `from` to `to`, replacing
  # `to` if it exists: atomically, on the same file system, so writing a
  # temporary file and renaming it over the real one never leaves a reader
  # a half-written file.
  @[Creme::SchemeFn("rename-file", min: 2, max: 2)]
  def rename_file(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    from = file_str_arg(args[0], "rename-file")
    to = file_str_arg(args[1], "rename-file")
    begin
      File.rename(from, to)
    rescue ex : Exception
      raise SchemeFileError.new("rename-file: #{ex.message}")
    end
    NIL.as(SchemeValue)
  end

  # (create-directory path) -> unspecified. Creates the directory and any
  # missing parents, like `mkdir -p`; an existing directory is fine.
  @[Creme::SchemeFn("create-directory", min: 1, max: 1)]
  def create_directory(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    path = file_str_arg(args[0], "create-directory")
    begin
      Dir.mkdir_p(path)
    rescue ex : Exception
      raise SchemeFileError.new("create-directory: #{ex.message}")
    end
    NIL.as(SchemeValue)
  end

  @[Creme::SchemeFn("file-append", min: 2, max: 2)]
  def file_append(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    path = file_str_arg(args[0], "file-append")
    content = file_str_arg(args[1], "file-append")
    begin
      File.open(path, "a", &.print(content))
    rescue ex : Exception
      raise SchemeFileError.new("file-append: #{ex.message}")
    end
    NIL.as(SchemeValue)
  end

  # (current-directory) -> the process's current working directory
  # (absolute) — e.g. so a script can turn an absolute path it was handed
  # (a SourcePos.file, a profiler entry, ...) back into one relative to
  # where it was invoked from for display purposes.
  # (directory-files dir) -> the names in dir, sorted, without "." and "..";
  # not the full paths: (path-join dir name) gives one.
  @[Creme::SchemeFn("directory-files", min: 1, max: 1)]
  def directory_files(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    dir = file_str_arg(args[0], "directory-files")
    begin
      Creme.a_to_list(Dir.children(dir).sort!.map { |name| SchemeStr.new(name).as(SchemeValue) })
    rescue ex : File::Error
      raise SchemeFileError.new("directory-files: #{ex.message}")
    end
  end

  # (delete-directory path) -> unspecified. Removes an empty directory, as rmdir(2): a missing or non-empty one is
  # an error.
  @[Creme::SchemeFn("delete-directory", min: 1, max: 1)]
  def delete_directory(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    path = file_str_arg(args[0], "delete-directory")
    begin
      Dir.delete(path)
    rescue ex : File::Error
      raise SchemeFileError.new("delete-directory: #{ex.message}")
    end
    NIL.as(SchemeValue)
  end

  # (file-regular? path) -> #t when path is a regular file (a link is followed), #f for a directory, anything
  # else, or nothing there.
  @[Creme::SchemeFn("file-regular?", min: 1, max: 1)]
  def file_regular_p(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeBool.of(File.file?(file_str_arg(args[0], "file-regular?")))
  end

  # (file-directory? path) -> #t when path is a directory (a link is followed), #f for anything else or nothing there.
  @[Creme::SchemeFn("file-directory?", min: 1, max: 1)]
  def file_directory_p(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeBool.of(Dir.exists?(file_str_arg(args[0], "file-directory?")))
  end

  # (copy-file from to) -> unspecified. Copies the file from (a link is followed) to to, its bytes and permission
  # bits; a file at to is replaced.
  @[Creme::SchemeFn("copy-file", min: 2, max: 2)]
  def copy_file(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    from = file_str_arg(args[0], "copy-file")
    to = file_str_arg(args[1], "copy-file")
    begin
      File.copy(from, to)
    rescue ex : File::Error | IO::Error
      raise SchemeFileError.new("copy-file: #{ex.message}")
    end
    NIL.as(SchemeValue)
  end

  # (copy-tree from to) -> unspecified. Copies from to to as `cp -R` does: a directory with everything in it (to and
  # its missing parents are made), files with their permission bits, links as links; sockets, FIFOs and devices are
  # left out.
  @[Creme::SchemeFn("copy-tree", min: 2, max: 2)]
  def copy_tree(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    from = file_str_arg(args[0], "copy-tree")
    to = file_str_arg(args[1], "copy-tree")
    begin
      copy_tree_into(from, to)
    rescue ex : File::Error | IO::Error
      raise SchemeFileError.new("copy-tree: #{ex.message}")
    end
    NIL.as(SchemeValue)
  end

  # (delete-tree path) -> unspecified. Removes path and, for a directory, everything in it, as `rm -rf` does: a link
  # is removed, never followed; nothing there is fine. "" and "/" are refused.
  @[Creme::SchemeFn("delete-tree", min: 1, max: 1)]
  def delete_tree(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    path = file_str_arg(args[0], "delete-tree")
    raise SchemeFileError.new("delete-tree: refusing to delete #{path.inspect}") if path.empty? || File.expand_path(path) == "/"
    begin
      delete_tree_at(path)
    rescue ex : File::Error | IO::Error
      raise SchemeFileError.new("delete-tree: #{ex.message}")
    end
    NIL.as(SchemeValue)
  end

  # (make-temp-directory [prefix [parent]]) -> the path of a new, empty directory "<prefix>-<random>" (mode 700) in
  # parent (default: $TMPDIR, else /tmp); prefix defaults to "tmp". It is made with mkdir(2), which fails for a name
  # that is taken, so no other program can be handed the same directory. (creme tempfile) exports it.
  @[Creme::SchemeFn("make-temp-directory", min: 0, max: 2)]
  def make_temp_directory(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    prefix = args.size > 0 ? file_str_arg(args[0], "make-temp-directory") : "tmp"
    parent = args.size > 1 ? file_str_arg(args[1], "make-temp-directory") : Dir.tempdir
    20.times do
      path = File.join(parent, "#{prefix}-#{Random::Secure.hex(6)}")
      begin
        Dir.mkdir(path, 0o700)
        return SchemeStr.new(path).as(SchemeValue)
      rescue File::AlreadyExistsError
      rescue ex : File::Error
        raise SchemeFileError.new("make-temp-directory: #{ex.message}")
      end
    end
    raise SchemeFileError.new("make-temp-directory: no free name in #{parent}")
  end

  private def copy_tree_into(from : String, to : String) : Nil
    info = File.info(from, follow_symlinks: false)
    if info.symlink?
      File.symlink(File.readlink(from), to)
    elsif info.directory?
      Dir.mkdir_p(to)
      Dir.each_child(from) { |name| copy_tree_into(File.join(from, name), File.join(to, name)) }
    elsif info.file?
      File.copy(from, to)
    end
  end

  private def delete_tree_at(path : String) : Nil
    info = File.info?(path, follow_symlinks: false)
    return unless info
    if info.directory?
      Dir.each_child(path) { |name| delete_tree_at(File.join(path, name)) }
      Dir.delete(path)
    else
      File.delete(path)
    end
  end

  @[Creme::SchemeFn("current-directory", min: 0, max: 0)]
  def current_directory(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeStr.new(Dir.current).as(SchemeValue)
  end

  @[Creme::SchemeFn("file-lines", min: 1, max: 1)]
  def file_lines(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    path = file_str_arg(args[0], "file-lines")
    raise SchemeFileError.new("file-lines: file not found: #{path}") unless File.exists?(path)
    Creme.a_to_list(File.read_lines(path).map { |line| SchemeStr.new(line).as(SchemeValue) })
  end

  @[Creme::SchemeFn("file-size", min: 1, max: 1)]
  def file_size(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    path = file_str_arg(args[0], "file-size")
    raise SchemeFileError.new("file-size: file not found: #{path}") unless File.exists?(path)
    SchemeInt.new(File.size(path).to_i64)
  end

  private def file_str_arg(v : SchemeValue, who : String) : String
    raise SchemeRuntimeError.new("#{who}: expected string, got #{v.write_string}") unless v.is_a?(SchemeStr)
    v.value
  end
end

module Creme
  class Interpreter
    register_library ["creme", "builtin", "file"] do |env|
      register_module(Creme::Builtins::FileLibrary, env) +
        register_module(Creme::Builtins::FileExtra, env)
    end
  end
end
