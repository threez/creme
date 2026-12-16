# (creme spec-runner), generated from modules/creme/spec-runner.sld by `make libs`:
# do not edit. `require "creme/library/spec-runner"` compiles it into a
# program, with every library it imports.
require "../core"
require "./env"
require "./process"
require "./scheme/base"
require "./scheme/cxr"
require "./scheme/read"
require "./scheme/write"
require "./spec"
require "./string"

Creme::Embedded.add "creme/spec-runner.sld", {{ read_file("#{__DIR__}/../../../modules/creme/spec-runner.sld") }}
