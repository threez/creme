# (creme google chat), generated from modules/creme/google/chat.sld by `make libs`:
# do not edit. `require "creme/library/google/chat"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../data"
require "../extra"
require "../regex"
require "../scheme/base"
require "../scheme/char"
require "../string"
require "../time"
require "./gog"

Creme::Embedded.add "creme/google/chat.sld", {{ read_file("#{__DIR__}/../../../../modules/creme/google/chat.sld") }}
