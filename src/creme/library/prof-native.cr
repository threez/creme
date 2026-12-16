# (creme prof-native), generated from modules/creme/prof-native.sld by `make libs`:
# do not edit. `require "creme/library/prof-native"` compiles it into a
# program, with every library it imports.
require "../core"
{% unless flag?(:musl) %}
  require "../modules/creme/prof_native"
{% end %}

Creme::Embedded.add "creme/prof-native.sld", {{ read_file("#{__DIR__}/../../../modules/creme/prof-native.sld") }}
