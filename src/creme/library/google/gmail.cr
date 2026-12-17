# (creme google gmail), generated from modules/creme/google/gmail.sld by `make libs`:
# do not edit. `require "creme/library/google/gmail"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../data"
require "../digest"
require "../extra"
require "../file"
require "../html"
require "../mail"
require "../mime"
require "../path"
require "../regex"
require "../scheme/base"
require "../scheme/char"
require "../scheme/file"
require "../string"
require "../tempfile"
require "../uri"
require "./api"
require "./gog"

Creme::Embedded.add "creme/google/gmail.sld", {{ read_file("#{__DIR__}/../../../../modules/creme/google/gmail.sld") }}
