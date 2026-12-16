# Writes src/creme/library/: one Crystal file per bundled library (every
# modules/**/*.sld), so a host program compiles in only the libraries it
# requires. Each file requires creme/core, the Crystal file that implements
# any (creme builtin ...) family the library imports, and the lib file of
# every other library it imports; then it embeds the library's .sld source
# (and the files it includes) with a compile-time read_file, so the program
# can import it without modules/ on disk (see src/creme/eval/embedded.cr).
#
# Also writes src/creme/bundled.cr, the name -> require index import's
# "unknown library" error uses to say which require is missing.
#
# Run by `make libs` (scripts/gen_libs.cr); spec/scheme/libgen_spec.cr fails
# when the files on disk are not what this would write.
require "../src/creme/runtime"

module Creme::LibGen
  ROOT    = File.expand_path("..", __DIR__)
  MODULES = File.join(ROOT, "modules")
  SRC     = File.join(ROOT, "src", "creme")
  LIB     = File.join(SRC, "library")
  INDEX   = File.join(SRC, "bundled.cr")

  # Crystal files that only compile on some platforms, and the macro
  # condition under which a library file leaves them out.
  SKIP_WHEN = {"modules/creme/prof_native.cr" => "flag?(:musl)"}

  record Library, name : Array(String), sld : String, imports : Array(Array(String)), files : Array(String) do
    def name_string : String
      name.join(' ')
    end

    # (creme json) -> "json", (creme syntax ruby) -> "syntax/ruby",
    # (scheme base) -> "scheme/base", (dialect ruby) -> "dialect/ruby".
    def target : String
      (name.first == "creme" ? name[1..] : name).join('/')
    end
  end

  # Every file this generator owns, path => content.
  def self.expected : Hash(String, String)
    natives = native_files
    in_runtime = runtime_files
    paths = Dir.glob(File.join(MODULES, "**", "*.sld")).sort!
    names = paths.map { |path| library_name(path) }
    known = names.map(&.join(' ')).to_set + natives.keys.to_set
    libraries = paths.map { |path| read_library(path, known) }
    by_name = libraries.to_h { |library| {library.name_string, library} }

    out = {} of String => String
    libraries.each do |library|
      raise "#{library.sld}: a library name must have more than `creme`" if library.target.empty?
      file = File.join(LIB, library.target + ".cr")
      raise "#{library.sld} and another library both map to #{file}" if out.has_key?(file)
      out[file] = lib_file(library, file, by_name, natives, in_runtime)
    end
    out[INDEX] = index_file(libraries)
    out
  end

  # Writes every expected file and removes library files no library maps to.
  def self.write : Nil
    files = expected
    files.each do |path, content|
      Dir.mkdir_p(File.dirname(path))
      File.write(path, content) unless File.exists?(path) && File.read(path) == content
    end
    stale.each { |path| File.delete(path) }
  end

  # Paths whose content differs from what `write` would put there, plus
  # stale lib files: empty when src/creme/library/ is current.
  def self.outdated : Array(String)
    files = expected
    changed = files.compact_map { |path, content| path unless File.exists?(path) && File.read(path) == content }
    (changed + stale(files)).map(&.lchop(ROOT + "/"))
  end

  private def self.stale(files = expected) : Array(String)
    Dir.glob(File.join(LIB, "**", "*.cr")).reject { |path| files.has_key?(path) }.sort!
  end

  # "creme builtin json" => the absolute path of the Crystal file whose
  # register_library declares it.
  private def self.native_files : Hash(String, String)
    map = {} of String => String
    Dir.glob(File.join(SRC, "modules", "**", "*.cr")).sort!.each do |path|
      File.read(path).scan(/register_library\s*\(?\s*\[\s*"creme",\s*"builtin",\s*"([^"]+)"\s*\]/) do |match|
        map["creme builtin #{match[1]}"] = path
      end
    end
    map
  end

  # The files src/creme/runtime.cr requires: always compiled in already.
  private def self.runtime_files : Set(String)
    File.read(File.join(SRC, "runtime.cr")).scan(/^require "\.\/([^"]+)"/).map { |match| File.join(SRC, match[1] + ".cr") }.to_set
  end

  private def self.library_name(path : String) : Array(String)
    SchemeLibrary.parse_library_name(define_library(path)[0])
  end

  # The parts of the one (define-library ...) form a .sld file holds.
  private def self.define_library(path : String) : Array(SchemeValue)
    forms = Reader.read_all(File.read(path), path)
    form = forms.first?
    unless forms.size == 1 && form.is_a?(Cons) && (head = form.car).is_a?(SchemeSym) && head.name == "define-library"
      raise "#{path}: expected exactly one (define-library ...) form"
    end
    parts = Creme.list_to_a(form.cdr)
    raise "#{path}: malformed define-library" if parts.empty?
    parts
  end

  private def self.read_library(path : String, known : Set(String)) : Library
    parts = define_library(path)
    name = SchemeLibrary.parse_library_name(parts[0])
    relative = path.lchop(MODULES + "/")
    expected = name.join('/') + ".sld"
    raise "#{relative} defines (#{name.join(' ')}), which import looks for in #{expected}" unless relative == expected
    imports = [] of Array(String)
    files = [] of String
    declarations(parts[1..], File.dirname(relative), known, imports, files)
    Library.new(name, relative, imports.uniq, files.uniq)
  end

  # Walks define-library declarations (and the cond-expand clauses the native
  # interpreter would take) for imports and included files, the latter as
  # paths under modules/.
  private def self.declarations(decls : Array(SchemeValue), dir : String, known : Set(String),
                                imports : Array(Array(String)), files : Array(String)) : Nil
    decls.each do |decl|
      next unless decl.is_a?(Cons) && (tag = decl.car).is_a?(SchemeSym)
      args = Creme.list_to_a(decl.cdr)
      case tag.name
      when "import"
        args.each { |set| imports << import_base(set) }
      when "include", "include-ci"
        args.each { |arg| included(arg, dir, known, imports, files, nested: false) }
      when "include-library-declarations"
        args.each { |arg| included(arg, dir, known, imports, files, nested: true) }
      when "cond-expand"
        clause = args.find { |candidate| candidate.is_a?(Cons) && requirement?(candidate.car, known) }
        declarations(Creme.list_to_a(clause.as(Cons).cdr), dir, known, imports, files) if clause
      end
    end
  end

  # An included file: embedded too, and walked for its own nested includes
  # (an include-library-declarations file for declarations).
  private def self.included(arg : SchemeValue, dir : String, known : Set(String),
                            imports : Array(Array(String)), files : Array(String), nested : Bool) : Nil
    raise "include: expects string filenames, got #{arg.write_string}" unless arg.is_a?(SchemeStr)
    relative = File.join(dir, arg.value)
    path = File.join(MODULES, relative)
    raise "include: #{relative}: file not found" unless File.exists?(path)
    return if files.includes?(relative)
    files << relative
    forms = Reader.read_all(File.read(path), path)
    if nested
      declarations(forms, File.dirname(relative), known, imports, files)
    else
      forms.each do |form|
        next unless form.is_a?(Cons) && (head = form.car).is_a?(SchemeSym) && head.name.in?("include", "include-ci")
        Creme.list_to_a(form.cdr).each { |a| included(a, File.dirname(relative), known, imports, files, nested: false) }
      end
    end
  end

  # (only (a b) ...), (prefix (a b) p), ... -> ["a", "b"]
  private def self.import_base(set : SchemeValue) : Array(String)
    if set.is_a?(Cons) && (head = set.car).is_a?(SchemeSym) && head.name.in?("only", "except", "prefix", "rename") &&
       (rest = set.cdr).is_a?(Cons) && rest.car.is_a?(Cons)
      return import_base(rest.car)
    end
    SchemeLibrary.parse_library_name(set)
  end

  # A cond-expand requirement, as the native interpreter would decide it for
  # a program that has every library compiled in.
  private def self.requirement?(req : SchemeValue, known : Set(String)) : Bool
    case req
    when SchemeSym
      req.name == "else"
    when Cons
      head = req.car
      args = Creme.list_to_a(req.cdr)
      return false unless head.is_a?(SchemeSym)
      case head.name
      when "library" then args.size == 1 && known.includes?(SchemeLibrary.parse_library_name(args[0]).join(' '))
      when "and"     then args.all? { |a| requirement?(a, known) }
      when "or"      then args.any? { |a| requirement?(a, known) }
      when "not"     then args.size == 1 && !requirement?(args[0], known)
      else                false
      end
    else
      false
    end
  end

  private def self.lib_file(library : Library, file : String, by_name : Hash(String, Library),
                            natives : Hash(String, String), in_runtime : Set(String)) : String
    dir = File.dirname(file)
    requires = [] of {String, String?}
    library.imports.each do |import|
      key = import.join(' ')
      if other = by_name[key]?
        next if other == library
        requires << {require_path(dir, File.join(LIB, other.target + ".cr")), nil}
      elsif native = natives[key]?
        next if in_runtime.includes?(native)
        requires << {require_path(dir, native), SKIP_WHEN[native.lchop(SRC + "/")]?}
      elsif !key.in?("creme builtin base", "creme builtin write")
        raise "#{library.sld}: imports (#{key}), which is neither a bundled library nor a (creme builtin ...) family"
      end
    end
    requires.uniq!.sort_by!(&.[0])

    String.build do |io|
      io << "# (" << library.name_string << "), generated from modules/" << library.sld << " by `make libs`:\n"
      io << "# do not edit. `require \"creme/library/" << library.target << "\"` compiles it into a\n"
      io << "# program, with every library it imports.\n"
      io << "require \"" << require_path(dir, File.join(SRC, "core.cr")) << "\"\n"
      requires.each do |path, skip|
        if skip
          io << "{% unless " << skip << " %}\n  require \"" << path << "\"\n{% end %}\n"
        else
          io << "require \"" << path << "\"\n"
        end
      end
      io << "\n"
      ([library.sld] + library.files).each do |path|
        io << "Creme::Embedded.add " << path.inspect << ", {{ read_file(\"\#{__DIR__}/"
        io << relative(dir, File.join(MODULES, path)).lchop("./") << "\") }}\n"
      end
    end
  end

  private def self.index_file(libraries : Array(Library)) : String
    String.build do |io|
      io << "# Generated by `make libs` (scripts/gen_libs.cr): do not edit. Every library\n"
      io << "# bundled with creme, and the require that compiles it into a program; import's\n"
      io << "# \"unknown library\" error names it (see eval/embedded.cr).\n"
      io << "module Creme::Embedded\n"
      io << "  BUNDLED = {\n"
      width = libraries.max_of(&.name_string.inspect.size)
      libraries.sort_by(&.name_string).each do |library|
        io << "    " << library.name_string.inspect.ljust(width) << " => " << "creme/library/#{library.target}".inspect << ",\n"
      end
      io << "  }\n"
      io << "end\n"
    end
  end

  # A .cr file as a require path from `dir`: "./x", "../y/z", no extension.
  private def self.require_path(dir : String, file : String) : String
    relative(dir, file).rchop(".cr")
  end

  # `target` relative to `dir` ("./x.cr", "../y/z.sld").
  private def self.relative(dir : String, target : String) : String
    from = dir.split('/').reject(&.empty?)
    to = target.split('/').reject(&.empty?)
    common = 0
    while common < from.size && common < to.size && from[common] == to[common]
      common += 1
    end
    up = from.size - common
    rest = to[common..].join('/')
    up == 0 ? "./#{rest}" : ("../" * up) + rest
  end
end
