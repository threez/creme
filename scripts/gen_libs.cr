# `make libs`: (re)writes src/creme/library/ and src/creme/bundled.cr from
# modules/**/*.sld (see libgen.cr). `--check` writes nothing and exits 1 when
# they are out of date.
require "./libgen"

if ARGV.includes?("--check")
  outdated = Creme::LibGen.outdated
  if outdated.empty?
    puts "src/creme/library is current"
  else
    STDERR.puts "out of date (run `make libs`):"
    outdated.each { |path| STDERR.puts "  #{path}" }
    exit 1
  end
else
  Creme::LibGen.write
  puts "wrote src/creme/library and src/creme/bundled.cr"
end
