#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
DEV_DIR="$(cd "${PROJECT_ROOT}/.." && pwd)"
TAP_DIR="${DEV_DIR}/homebrew-tap"

cd "${PROJECT_ROOT}"

VERSION=$(grep 'static let current' Sources/MonoPod/Domain/Version/MonoPodVersion.swift | awk -F'"' '{print $2}')
TAG_NAME="v${VERSION}"
SOURCE_URL="https://github.com/joaooliveiratech/MonoPod/archive/refs/tags/${TAG_NAME}.tar.gz"

echo "=============================================="
echo "Publishing MonoPod ${TAG_NAME} source formula to Homebrew Tap"
echo "=============================================="

# 1. Verify tests pass locally before publishing formula
echo "==> Running tests..."
make test

# 2. Compute SHA256 of GitHub source tag tarball (no binary release assets)
echo "==> Fetching source tarball checksum for ${TAG_NAME}..."
SHA256=$(curl -sSL "${SOURCE_URL}" | shasum -a 256 | awk '{print $1}')
echo "==> Source SHA-256: ${SHA256}"

# 3. Generate source-only Homebrew Formula
mkdir -p "${PROJECT_ROOT}/packaging/homebrew"
cat <<EOF > "${PROJECT_ROOT}/packaging/homebrew/monopod.rb"
class Monopod < Formula
  desc "Native standalone Apple iPod manager for Apple Silicon macOS"
  homepage "https://github.com/joaooliveiratech/MonoPod"
  url "https://github.com/joaooliveiratech/MonoPod/archive/refs/tags/v${VERSION}.tar.gz"
  sha256 "${SHA256}"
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
EOF

# 4. Clone or update homebrew-tap
echo "==> Updating Homebrew tap at ${TAP_DIR}..."
if [ ! -d "${TAP_DIR}" ]; then
  git clone https://github.com/joaooliveiratech/homebrew-tap.git "${TAP_DIR}"
fi

cd "${TAP_DIR}"
git checkout main
git pull origin main || true
mkdir -p Formula
cp "${PROJECT_ROOT}/packaging/homebrew/monopod.rb" Formula/monopod.rb

git add Formula/monopod.rb
if git diff --cached --quiet; then
  echo "==> No changes in Formula/monopod.rb"
else
  git commit -m "monopod ${VERSION}"
  git push origin main
  echo "==> Formula published successfully to joaooliveiratech/homebrew-tap!"
fi

echo "=============================================="
echo "Successfully published MonoPod ${TAG_NAME} to Homebrew!"
echo "Install via: brew install joaooliveiratech/tap/monopod"
echo "=============================================="
