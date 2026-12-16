# (scheme lazy), generated from modules/scheme/lazy.sld by `make libs`:
# do not edit. `require "creme/library/scheme/lazy"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../../modules/scheme/lazy"

Creme::Embedded.add "scheme/lazy.sld", {{ read_file("#{__DIR__}/../../../../modules/scheme/lazy.sld") }}
