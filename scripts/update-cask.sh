#!/bin/sh
# Point the Homebrew cask at a built package.
# Usage: scripts/update-cask.sh build/SaveToNotes-<version>.pkg
set -eu
PKG="${1:?Usage: $0 build/SaveToNotes-<version>.pkg}"
VERSION="$(basename "$PKG" .pkg)"
VERSION="${VERSION#SaveToNotes-}"
SHA="$(shasum -a 256 "$PKG" | cut -d ' ' -f 1)"
CASK="$(dirname "$0")/../packaging/homebrew/savetonotes.rb"
sed -i '' -e "s/^  version \".*\"/  version \"$VERSION\"/" -e "s/^  sha256 \".*\"/  sha256 \"$SHA\"/" "$CASK"
echo "$CASK: version $VERSION, sha256 $SHA"
