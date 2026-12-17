# (creme command), generated from modules/creme/command.sld by `make libs`:
# do not edit. `require "creme/library/command"` compiles it into a
# program, with every library it imports.
require "../core"
require "./data"
require "./extra"
require "./file"
require "./process"
require "./scheme/base"
require "./scheme/cxr"
require "./string"
require "./tempfile"
require "./time"

Creme::Embedded.add "creme/command.sld", {{ read_file("#{__DIR__}/../../../modules/creme/command.sld") }}
