# (creme compiler spec-helper), generated from modules/creme/compiler/spec-helper.sld by `make libs`:
# do not edit. `require "creme/library/compiler/spec-helper"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../bootstrap"
require "../bytecode"
require "../extra"
require "../file"
require "../peg"
require "../regex"
require "../scheme/base"
require "../scheme/eval"
require "../scheme/lazy"
require "../scheme/read"
require "../scheme/write"
require "../spec"
require "../string"
require "./compiler"
require "./reader"

Creme::Embedded.add "creme/compiler/spec-helper.sld", {{ read_file("#{__DIR__}/../../../../modules/creme/compiler/spec-helper.sld") }}
