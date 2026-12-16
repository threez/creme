# (creme mime), generated from modules/creme/mime.sld by `make libs`:
# do not edit. `require "creme/library/mime"` compiles it into a
# program, with every library it imports.
require "../core"
require "./bytes"
require "./command"
require "./extra"
require "./file"
require "./hash-table"
require "./mail"
require "./regex"
require "./scheme/base"
require "./scheme/char"
require "./scheme/cxr"
require "./scheme/file"
require "./secure-random"
require "./string"
require "./tempfile"
require "./time"

Creme::Embedded.add "creme/mime.sld", {{ read_file("#{__DIR__}/../../../modules/creme/mime.sld") }}
