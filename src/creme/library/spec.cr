# (creme spec), generated from modules/creme/spec.sld by `make libs`:
# do not edit. `require "creme/library/spec"` compiles it into a
# program, with every library it imports.
require "../core"
require "./extra"
require "./introspection"
require "./scheme/base"
require "./scheme/cxr"
require "./scheme/process-context"
require "./scheme/write"
require "./term"

Creme::Embedded.add "creme/spec.sld", {{ read_file("#{__DIR__}/../../../modules/creme/spec.sld") }}
