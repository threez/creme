# (creme compiler compiler), generated from modules/creme/compiler/compiler.sld by `make libs`:
# do not edit. `require "creme/library/compiler/compiler"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../bootstrap"
require "../bytecode"
require "../file"
require "../introspection"
require "../path"
require "../scheme/base"
require "../scheme/complex"
require "../scheme/cxr"
require "../scheme/eval"
require "../scheme/inexact"
require "./reader"

Creme::Embedded.add "creme/compiler/compiler.sld", {{ read_file("#{__DIR__}/../../../../modules/creme/compiler/compiler.sld") }}
