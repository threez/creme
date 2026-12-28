# (creme path), generated from modules/creme/path.sld by `make libs`:
# do not edit. `require "creme/library/path"` compiles it into a
# program, with every library it imports.
require "../core"
require "./file"
require "./format"
require "./scheme/base"
require "./scheme/file"
require "./scheme/process-context"
require "./string"

Creme::Embedded.add "creme/path.sld", {{ read_file("#{__DIR__}/../../../modules/creme/path.sld") }}
