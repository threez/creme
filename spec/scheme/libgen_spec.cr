require "../spec_helper"
require "../../scripts/libgen"

describe "src/creme/library" do
  it "is what `make libs` writes from modules/" do
    Creme::LibGen.outdated.should eq([] of String)
  end
end
