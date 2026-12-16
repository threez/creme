# The interpreter with every R7RS-small library: (scheme base), (scheme char),
# (scheme inexact), (scheme file), ... compiled in, their .sld frontends
# embedded, so `(import (scheme base))` works without creme's modules/
# directory on disk. Add (creme ...) libraries one by one:
#
#   require "creme/core"
#   require "creme/library/json"     # (creme json)
#   require "creme/library/string"   # (creme string)
#
# `require "creme"` is everything at once.
require "./runtime"
require "./library/scheme/*"
