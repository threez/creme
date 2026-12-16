# (creme secure-random), generated from modules/creme/secure-random.sld by `make libs`:
# do not edit. `require "creme/library/secure-random"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/secure_random"

Creme::Embedded.add "creme/secure-random.sld", {{ read_file("#{__DIR__}/../../../modules/creme/secure-random.sld") }}
