# (scheme file), generated from modules/scheme/file.sld by `make libs`:
# do not edit. `require "creme/library/scheme/file"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../../modules/creme/file"

Creme::Embedded.add "scheme/file.sld", {{ read_file("#{__DIR__}/../../../../modules/scheme/file.sld") }}
