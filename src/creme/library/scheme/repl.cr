# (scheme repl), generated from modules/scheme/repl.sld by `make libs`:
# do not edit. `require "creme/library/scheme/repl"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../../modules/scheme/repl"

Creme::Embedded.add "scheme/repl.sld", {{ read_file("#{__DIR__}/../../../../modules/scheme/repl.sld") }}
