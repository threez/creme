# (creme version), generated from modules/creme/version.sld by `make libs`:
# do not edit. `require "creme/library/version"` compiles it into a
# program, with every library it imports.
require "../core"
require "./introspection"
require "./scheme/base"

Creme::Embedded.add "creme/version.sld", {{ read_file("#{__DIR__}/../../../modules/creme/version.sld") }}
