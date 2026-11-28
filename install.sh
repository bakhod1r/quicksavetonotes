#!/bin/sh
# Build SaveToNotes, install it to ~/Applications and start it at login.
set -eu
cd "$(dirname "$0")"
APP="$HOME/Applications/SaveToNotes.app"
AGENT="$HOME/Library/LaunchAgents/local.savetonotes.plist"

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$HOME/Library/LaunchAgents"
swiftc -O Sources/*.swift -o "$APP/Contents/MacOS/SaveToNotes"
cp Info.plist "$APP/Contents/Info.plist"
cp assets/AppIcon.icns assets/menubar.pdf "$APP/Contents/Resources/"
# a local certificate (scripts/setup-signing.sh) keeps the signature, and so the Accessibility grant, across builds
IDENTITY="SaveToNotes Local"
if security find-identity -p codesigning | grep -qF "\"$IDENTITY\""; then
  SIGNED=1
  codesign --force -s "$IDENTITY" "$APP" || {
    echo "Signing with '$IDENTITY' failed. Try scripts/setup-signing.sh --trust, or remove the certificate." >&2
    exit 1
  }
else
  SIGNED=
  codesign --force -s - "$APP"
fi
# refresh the cached icon shown in Finder and System Settings
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP"

cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>local.savetonotes</string>
<key>ProgramArguments</key><array><string>$APP/Contents/MacOS/SaveToNotes</string></array>
<key>RunAtLoad</key><true/>
<key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
</dict></plist>
PLIST

launchctl bootout "gui/$(id -u)/local.savetonotes" 2>/dev/null || true
# an ad-hoc signature changes on every build, so the old grant no longer applies
[ -n "$SIGNED" ] || tccutil reset Accessibility local.savetonotes >/dev/null 2>&1 || true
sleep 1
launchctl bootstrap "gui/$(id -u)" "$AGENT"
echo "Installed. Enable SaveToNotes in System Settings > Privacy & Security > Accessibility."
