# (creme mail), generated from modules/creme/mail.sld by `make libs`:
# do not edit. `require "creme/library/mail"` compiles it into a
# program, with every library it imports.
require "../core"
require "./regex"
require "./scheme/base"
require "./scheme/char"
require "./string"

Creme::Embedded.add "creme/mail.sld", {{ read_file("#{__DIR__}/../../../modules/creme/mail.sld") }}
