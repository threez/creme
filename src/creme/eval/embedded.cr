# ===========================================================================
# Embedded library sources
# ===========================================================================
#
# The .sld source of every bundled library this program was compiled with
# (and every file such a library `include`s), keyed by its path under
# modules/ ("creme/json.sld", "creme/raft-scheme/core.scm"). Each
# src/creme/library/*.cr file adds its own library at program start with
# `Embedded.add` and a compile-time `read_file`, so an embedding host's binary
# can `(import (creme json))` without creme's modules/ directory on disk.
#
# `import` looks in library_search_path first and here second: a modules/
# directory on the search path (the creme CLI's ./modules) still wins, so an
# edited .sld takes effect without a rebuild.
module Creme
  module Embedded
    # The directory an embedded library is read from, as `include` and error
    # messages see it: "(embedded)/creme/json.sld".
    ROOT = "(embedded)"

    SOURCES = {} of String => String

    # Adds (or replaces) the source of one embedded file.
    def self.add(path : String, source : String) : Nil
      SOURCES[path] = source
    end

    def self.[]?(path : String) : String?
      SOURCES[path]?
    end

    # "(embedded)/creme/raft-scheme" + "core.scm" -> "creme/raft-scheme/core.scm",
    # or nil when `dir` is not an embedded directory.
    def self.key_in(dir : String, filename : String) : String?
      prefix = ROOT + "/"
      return unless dir == ROOT || dir.starts_with?(prefix)
      File.join(dir.lchop(ROOT).lchop('/'), filename).lchop('/')
    end

    # The name of every embedded library, as `available_libraries` lists them
    # ("creme json").
    def self.library_names : Array(String)
      SOURCES.keys.select(&.ends_with?(".sld")).map(&.rchop(".sld").split('/').join(' '))
    end

    # Why a bundled library is missing, for import's "unknown library" error:
    # it ships with creme but this program did not require it.
    def self.missing_hint(name : String) : String?
      return if SOURCES.has_key?(name.split(' ').join('/') + ".sld")
      path = BUNDLED[name]?
      path && %(: it is bundled with creme but not compiled into this program; add `require "#{path}"`)
    end
  end
end
