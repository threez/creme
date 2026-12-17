# (creme google api), generated from modules/creme/google/api.sld by `make libs`:
# do not edit. `require "creme/library/google/api"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../data"
require "../extra"
require "../http"
require "../process"
require "../scheme/base"
require "../scheme/char"
require "../string"
require "../uri"

Creme::Embedded.add "creme/google/api.sld", {{ read_file("#{__DIR__}/../../../../modules/creme/google/api.sld") }}
