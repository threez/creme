# (creme imap), generated from modules/creme/imap.sld by `make libs`:
# do not edit. `require "creme/library/imap"` compiles it into a
# program, with every library it imports.
require "../core"
require "./bytes"
require "./extra"
require "./regex"
require "./scheme/base"
require "./scheme/char"
require "./scheme/cxr"
require "./socket"
require "./string"
require "./time"

Creme::Embedded.add "creme/imap.sld", {{ read_file("#{__DIR__}/../../../modules/creme/imap.sld") }}
