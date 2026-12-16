# (creme bytecode), generated from modules/creme/bytecode.sld by `make libs`:
# do not edit. `require "creme/library/bytecode"` compiles it into a
# program, with every library it imports.
require "../core"
require "./bytes"
require "./hash-table"
require "./math"
require "./scheme/base"
require "./scheme/complex"
require "./scheme/cxr"
require "./scheme/inexact"
require "./zstd"

Creme::Embedded.add "creme/bytecode.sld", {{ read_file("#{__DIR__}/../../../modules/creme/bytecode.sld") }}
