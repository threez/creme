# (creme mcp-client), generated from modules/creme/mcp-client.sld by `make libs`:
# do not edit. `require "creme/library/mcp-client"` compiles it into a
# program, with every library it imports.
require "../core"
require "./data"
require "./extra"
require "./process"
require "./scheme/base"
require "./string"
require "./time"

Creme::Embedded.add "creme/mcp-client.sld", {{ read_file("#{__DIR__}/../../../modules/creme/mcp-client.sld") }}
