# (creme tempfile), generated from modules/creme/tempfile.sld by `make libs`:
# do not edit. `require "creme/library/tempfile"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/file"
require "./env"
require "./file"
require "./random"
require "./scheme/base"

Creme::Embedded.add "creme/tempfile.sld", {{ read_file("#{__DIR__}/../../../modules/creme/tempfile.sld") }}
