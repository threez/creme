require "../spec_helper"

# SchemeStr remembers the last char index -> byte offset it found, so that string-ref and substring over a string past
# ASCII are not a walk from the start each time. Every order of access must give what String#chars says.
describe Creme::SchemeStr do
  strings = [
    "plain ascii",
    "aä€😀b　cüß",
    String.new(Bytes[0x61, 0xC3, 0x62, 0xE2, 0x82, 0x63, 0xF0, 0x9F, 0x98, 0x80, 0xFF, 0x64]), # stray and cut-off bytes
    "",
  ]

  it "gives each char forward, backward and at random" do
    strings.each do |text|
      chars = text.chars
      s = Creme::SchemeStr.new(text)
      chars.each_index.map { |i| s.char_at(i) }.to_a.should eq(chars)
      chars.each_index.to_a.reverse.map { |i| s.char_at(i) }.should eq(chars.reverse)
      order = chars.each_index.to_a.shuffle(Random.new(7))
      order.map { |i| s.char_at(i) }.should eq(order.map { |i| chars[i] })
    end
  end

  it "slices by char index after any earlier access" do
    strings.each do |text|
      s = Creme::SchemeStr.new(text)
      n = text.size
      (0..n).each do |from|
        s.char_at(n - 1) if n > 0
        (from..n).each { |upto| s.char_slice(from, upto).should eq(text[from...upto]) }
      end
    end
  end

  it "forgets the position when the string is replaced" do
    s = Creme::SchemeStr.new("äöü")
    s.char_at(2).should eq('ü')
    s.value = "ab€d"
    s.char_at(2).should eq('€')
    s.char_at(3).should eq('d')
  end

  it "reads a byte that is no UTF-8 as the replacement character, as String#char_at does" do
    text = String.new(Bytes[0x61, 0xff, 0x62])
    s = Creme::SchemeStr.new(text)
    (0...text.size).map { |i| s.char_at(i) }.should eq((0...text.size).map { |i| text.char_at(i) })
    s.char_index(2).should eq(2)
  end

  it "maps a byte offset back to its char index, from any earlier position" do
    text = "aäb€c😀d"
    s = Creme::SchemeStr.new(text)
    [6, 0, 3, 5, 1, 7].each do |i|
      s.char_index(text.char_index_to_byte_index(i) || raise "no index #{i}").should eq(i)
    end
  end

  it "reads an ASCII string in constant time per character" do
    s = Creme::SchemeStr.new("a" * 400_000)
    started = Time.instant
    (0...400_000).each { |i| s.char_at(i) }
    s.char_slice(399_990, 400_000).should eq("a" * 10)
    (Time.instant - started).should be < 1.seconds
  end
end
