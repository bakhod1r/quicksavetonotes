#!/bin/sh
# Build a universal, unsigned installer: build/SaveToNotes-<version>.pkg
set -eu
cd "$(dirname "$0")"
VERSION="${1:-1.2.0}"
rm_safe() { [ ! -e "$1" ] || mv "$1" "$(mktemp -d)/"; }
rm_safe build
ROOT=build/root
APP="$ROOT/Applications/SaveToNotes.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$ROOT/Library/LaunchAgents"
for arch in arm64 x86_64; do
  swiftc -O -target "$arch-apple-macos13.0" Sources/*.swift -o "build/SaveToNotes-$arch"
done
lipo -create build/SaveToNotes-arm64 build/SaveToNotes-x86_64 -output "$APP/Contents/MacOS/SaveToNotes"
cp Info.plist "$APP/Contents/Info.plist"
cp assets/AppIcon.icns assets/menubar.pdf "$APP/Contents/Resources/"
plutil -insert CFBundleShortVersionString -string "$VERSION" "$APP/Contents/Info.plist"
codesign --force -s - "$APP"
cp pkg/local.savetonotes.plist "$ROOT/Library/LaunchAgents/"
pkgbuild --analyze --root "$ROOT" build/components.plist >/dev/null
plutil -replace 0.BundleIsRelocatable -bool NO build/components.plist
pkgbuild --root "$ROOT" --component-plist build/components.plist --scripts pkg/scripts \
  --identifier local.savetonotes --version "$VERSION" --install-location / \
  "build/SaveToNotes-$VERSION.pkg"
