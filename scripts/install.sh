#!/bin/bash
# Builds NextCal, installs NextCal.app into ~/Applications and starts it at every login.
#   scripts/install.sh                 build + install + start at login
#   scripts/install.sh --no-autostart  build + install only
set -euo pipefail
cd "$(dirname "$0")/.."

APP="$HOME/Applications/NextCal.app"
LABEL="app.nextcal.menubar"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
VERSION="$(cat VERSION)"

command -v swift >/dev/null || { echo "Swift is missing. Install the Xcode command line tools:  xcode-select --install"; exit 1; }

swift build -c release
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/NextCal "$APP/Contents/MacOS/NextCal"
cat > "$APP/Contents/Info.plist" <<PLIST_EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>$LABEL</string>
  <key>CFBundleName</key><string>NextCal</string>
  <key>CFBundleExecutable</key><string>NextCal</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>LSUIElement</key><true/>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
</dict></plist>
PLIST_EOF
codesign --force --sign - "$APP" >/dev/null 2>&1   # ad-hoc signature: the app runs only on this Mac

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
if [ "${1:-}" = "--no-autostart" ]; then
  rm -f "$PLIST"
  open "$APP"
else
  mkdir -p "$HOME/Library/LaunchAgents"
  cat > "$PLIST" <<AGENT_EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key><array><string>$APP/Contents/MacOS/NextCal</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
  <key>LimitLoadToSessionType</key><string>Aqua</string>
  <key>ProcessType</key><string>Interactive</string>
</dict></plist>
AGENT_EOF
  launchctl bootstrap "gui/$(id -u)" "$PLIST"
fi
echo "Installed $APP"
echo "Next: scripts/setup-calendar-app.sh (the Calendar app, if you do not have it yet), then sign in to Google there once."
