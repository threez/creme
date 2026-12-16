# (scheme eval), generated from modules/scheme/eval.sld by `make libs`:
# do not edit. `require "creme/library/scheme/eval"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../../modules/scheme/eval"

Creme::Embedded.add "scheme/eval.sld", {{ read_file("#{__DIR__}/../../../../modules/scheme/eval.sld") }}
