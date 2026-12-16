# The bare interpreter: reader, compiler, VM, the library system and the two
# libraries every interpreter has built in, (creme builtin base) and
# (creme builtin write) (what `auto_import_base` pre-binds). No other library
# is compiled in, not even (scheme base): see core.cr for R7RS-small, and
# src/creme/library/ for one `require` per bundled library.
#
#   require "creme/runtime"   # this file: the interpreter alone
#   require "creme/core"      # + every R7RS-small (scheme ...) library
#   require "creme/library/json"  # + (creme json), and core with it
#   require "creme"           # everything, as the creme CLI uses it
#
# The three (creme builtin ...) families below are here, not behind their own
# require, because their value types (SchemeHashTable, SchemeTreelist,
# SchemeBigDecimal) are members of the SchemeValue union (value/alias.cr).
require "./errors"
require "./value/values"
require "./value/box"
require "./compile/ast"
require "./compile/opcode"
require "./compile/chunk"
require "./compile/bytecode_closure"
require "./compile/bytecode_compiler"
require "./compile/disassembler"
require "./compile/icecreme_emitter"
require "./value/rational"
require "./value/complex"
require "./read/lexer"
require "./read/reader"
require "./env"
require "./compile/chunk_serializer"
require "./compile/chunk_deserializer"
require "./helpers"
require "./eval/object_pool"
require "./eval/complex_math"
require "./eval/builtin_helpers"
require "./eval/interpreter"
require "./eval/builtin_registration"
require "./compile/analyzer"
require "./eval/vm"
require "./eval/record"
require "./compile/syntax_rules"
require "./eval/library"
require "./eval/prelude"
require "./eval/embedded"
require "./eval/import"
require "./modules/scheme/base"
require "./modules/scheme/base/arithmetic"
require "./modules/scheme/base/pairs_lists"
require "./modules/scheme/base/vectors"
require "./modules/scheme/base/higher_order"
require "./modules/scheme/base/predicates"
require "./modules/scheme/base/strings"
require "./modules/scheme/base/io"
require "./modules/scheme/base/misc"
require "./modules/scheme/base/bytevectors"
require "./modules/scheme/base/exceptions"
require "./modules/scheme/base/write"
require "./modules/creme/big_decimal"
require "./modules/creme/hash_table"
require "./modules/creme/treelist"
require "./modules/scheme"
require "./modules/creme"
require "./bundled"
# Defines `alias SchemeValue = <union of all concrete value types>`; required
# after every file that defines one of those types (order-independent for
# resolution, but kept here for clarity).
require "./value/alias"
require "./runner"
require "./convert"

module Creme
  VERSION = "0.2.0"
end
