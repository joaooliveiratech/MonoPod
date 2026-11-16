class Monopod < Formula
  desc "Native standalone Apple iPod manager for Apple Silicon macOS"
  homepage "https://github.com/joaooliveiratech/MonoPod"
  url "https://github.com/joaooliveiratech/MonoPod/archive/refs/tags/v0.0.1.tar.gz"
  license "MIT"

  depends_on arch: :arm64
  depends_on :macos

  def install
    system "swift", "build", "-c", "release", "--disable-sandbox", "--arch", "arm64"
    bin.install ".build/release/MonoPod" => "monopod"
  end

  test do
    assert_predicate bin/"monopod", :exist?
  end
end
