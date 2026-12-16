# (creme logger), generated from modules/creme/logger.sld by `make libs`:
# do not edit. `require "creme/library/logger"` compiles it into a
# program, with every library it imports.
require "../core"
require "./scheme/base"
require "./scheme/write"
require "./string"
require "./time"

Creme::Embedded.add "creme/logger.sld", {{ read_file("#{__DIR__}/../../../modules/creme/logger.sld") }}
