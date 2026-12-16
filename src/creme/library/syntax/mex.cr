# (creme syntax mex), generated from modules/creme/syntax/mex.sld by `make libs`:
# do not edit. `require "creme/library/syntax/mex"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../reader"
require "../scheme/base"
require "../scheme/cxr"

Creme::Embedded.add "creme/syntax/mex.sld", {{ read_file("#{__DIR__}/../../../../modules/creme/syntax/mex.sld") }}
