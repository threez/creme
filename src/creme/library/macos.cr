# (creme macos), generated from modules/creme/macos.sld by `make libs`:
# do not edit. `require "creme/library/macos"` compiles it into a
# program, with every library it imports.
require "../core"
require "./command"
require "./data"
require "./extra"
require "./regex"
require "./scheme/base"
require "./string"

Creme::Embedded.add "creme/macos.sld", {{ read_file("#{__DIR__}/../../../modules/creme/macos.sld") }}
