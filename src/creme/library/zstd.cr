# (creme zstd), generated from modules/creme/zstd.sld by `make libs`:
# do not edit. `require "creme/library/zstd"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/zstd"

Creme::Embedded.add "creme/zstd.sld", {{ read_file("#{__DIR__}/../../../modules/creme/zstd.sld") }}
