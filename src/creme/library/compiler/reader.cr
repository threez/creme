# (creme compiler reader), generated from modules/creme/compiler/reader.sld by `make libs`:
# do not edit. `require "creme/library/compiler/reader"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../bytes"
require "../hash-table"
require "../peg"
require "../regex"
require "../scheme/base"
require "../scheme/char"
require "../scheme/complex"

Creme::Embedded.add "creme/compiler/reader.sld", {{ read_file("#{__DIR__}/../../../../modules/creme/compiler/reader.sld") }}
