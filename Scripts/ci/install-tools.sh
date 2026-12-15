#!/bin/zsh
# Installs the build tools CI needs, at pinned versions, and checks each
# download against a known SHA-256 before using it. Homebrew would install
# whatever version is current, and the release job runs these tools next to
# the Developer ID certificate and the Sparkle signing key.
#
#   Scripts/ci/install-tools.sh <dest-dir>
#
# Puts the tools' bin directories on GITHUB_PATH when run in GitHub Actions,
# and prints them otherwise.
#
# To raise a version: take the new SHA-256 from the release asset's digest on
# GitHub (xcodegen, SwiftLint) or from the Homebrew formula's checksum (create-dmg).
set -euo pipefail

DEST=${1:?usage: install-tools.sh <dest-dir>}
mkdir -p "$DEST"
DEST=${DEST:A}

XCODEGEN_VERSION=2.46.0
XCODEGEN_SHA256=4d9e34b62172d645eed6457cac13fc222569974098ef4ee9c3368bedf0196806
CREATE_DMG_VERSION=1.3.0
CREATE_DMG_SHA256=c50d2bc97c3d6292642bac55f530d247eaf4bf65ee605f26b4caf339383e381c
SWIFTLINT_VERSION=0.65.1
SWIFTLINT_SHA256=c1e429b0599cf1b516f369a2d9ec04eaf0e436f3c12b637df8851fa52ff694d0

# fetch <url> <sha256> <file>
fetch() {
  curl -fsSL --retry 3 -o "$3" "$1"
  echo "$2  $3" | shasum -a 256 -c - >/dev/null || {
    echo "Checksum mismatch for $1" >&2
    exit 1
  }
}

fetch "https://github.com/yonaskolb/XcodeGen/releases/download/$XCODEGEN_VERSION/xcodegen.zip" \
  $XCODEGEN_SHA256 "$DEST/xcodegen.zip"
unzip -q -o "$DEST/xcodegen.zip" -d "$DEST"

fetch "https://github.com/create-dmg/create-dmg/archive/refs/tags/v$CREATE_DMG_VERSION.tar.gz" \
  $CREATE_DMG_SHA256 "$DEST/create-dmg.tar.gz"
tar -xzf "$DEST/create-dmg.tar.gz" -C "$DEST"

fetch "https://github.com/realm/SwiftLint/releases/download/$SWIFTLINT_VERSION/portable_swiftlint.zip" \
  $SWIFTLINT_SHA256 "$DEST/swiftlint.zip"
mkdir -p "$DEST/swiftlint"
unzip -q -o "$DEST/swiftlint.zip" -d "$DEST/swiftlint"

PATHS=("$DEST/xcodegen/bin" "$DEST/create-dmg-$CREATE_DMG_VERSION" "$DEST/swiftlint")
if [[ -n ${GITHUB_PATH:-} ]]; then
  printf '%s\n' "${PATHS[@]}" >> "$GITHUB_PATH"
else
  printf '%s\n' "${PATHS[@]}"
fi
