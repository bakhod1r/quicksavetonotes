#!/bin/sh
# Build SaveToNotes, install it to ~/Applications and start it at login.
set -eu
cd "$(dirname "$0")"
APP="$HOME/Applications/SaveToNotes.app"
AGENT="$HOME/Library/LaunchAgents/local.savetonotes.plist"
LOG="$HOME/Library/Logs/SaveToNotes.log"

mkdir -p "$APP/Contents/MacOS" "$HOME/Library/LaunchAgents"
swiftc -O Sources/main.swift -o "$APP/Contents/MacOS/SaveToNotes"
cp Info.plist "$APP/Contents/Info.plist"
codesign --force -s - "$APP"

cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>local.savetonotes</string>
<key>ProgramArguments</key><array><string>$APP/Contents/MacOS/SaveToNotes</string></array>
<key>RunAtLoad</key><true/>
<key>KeepAlive</key><true/>
<key>StandardOutPath</key><string>$LOG</string>
<key>StandardErrorPath</key><string>$LOG</string>
</dict></plist>
PLIST

launchctl bootout "gui/$(id -u)/local.savetonotes" 2>/dev/null || true
# an ad-hoc signature changes on every build, so the old grant no longer applies
tccutil reset Accessibility local.savetonotes >/dev/null 2>&1 || true
sleep 1
launchctl bootstrap "gui/$(id -u)" "$AGENT"
echo "Installed. Enable SaveToNotes in System Settings > Privacy & Security > Accessibility, then run:"
echo "  launchctl kickstart -k gui/$(id -u)/local.savetonotes"
