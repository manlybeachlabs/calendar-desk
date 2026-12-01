#!/bin/bash
# Draws today's weekday and day number as the icon of the Calendar app, like Apple's Calendar does.
#   scripts/date-icon.sh              update the icon now
#   scripts/date-icon.sh --install    also refresh it every midnight and at login (launch agent)
#   scripts/date-icon.sh --uninstall  remove that launch agent
# ACCENT=<hex colour> changes the weekday colour (default Google blue, try ACCENT=ff3b30 for Apple red).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LABEL="app.nextcal.date-icon"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
SHARE="$HOME/.local/share/nextcal"

if [ "${1:-}" = "--uninstall" ]; then
  launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
  rm -f "$PLIST"; echo "Daily icon refresh removed."; exit 0
fi
if [ "${1:-}" = "--install" ]; then
  mkdir -p "$SHARE" "$HOME/Library/LaunchAgents"
  cp "$HERE/date-icon.sh" "$HERE/lib.sh" "$SHARE/"
  cat > "$PLIST" <<AGENT_EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key><array><string>/bin/bash</string><string>$SHARE/date-icon.sh</string></array>
  <key>RunAtLoad</key><true/>
  <key>StartCalendarInterval</key><dict><key>Hour</key><integer>0</integer><key>Minute</key><integer>1</integer></dict>
</dict></plist>
AGENT_EOF
  launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
  launchctl bootstrap "gui/$(id -u)" "$PLIST"
  echo "The icon now follows the date (every midnight and at login)."
  exit 0
fi

# shellcheck source=lib.sh
source "$HERE/lib.sh"
site="$(calendar_site)"
[ -n "$site" ] || { echo "No Calendar app found. Run scripts/setup-calendar-app.sh first."; exit 1; }
APP="$HOME/Applications/${site##*|}.app"
[ -d "$APP" ] || { echo "$APP not found."; exit 1; }

ACCENT="${ACCENT:-1a73e8}"
DOW="$(LC_ALL=en_US.UTF-8 date +%a | tr '[:lower:]' '[:upper:]')"
DAY="$(date +%-d)"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT

cat > "$WORK/icon.svg" <<SVG_EOF
<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
  <defs><filter id="sh" x="-10%" y="-10%" width="120%" height="125%">
    <feDropShadow dx="0" dy="12" stdDeviation="14" flood-color="#000" flood-opacity="0.28"/></filter></defs>
  <rect x="100" y="100" width="824" height="824" rx="185" fill="#ffffff" filter="url(#sh)"/>
  <text x="512" y="365" text-anchor="middle" font-family="SF Pro Display, Helvetica Neue, Helvetica, Arial, sans-serif"
        font-size="150" font-weight="700" letter-spacing="6" fill="#$ACCENT">$DOW</text>
  <text x="512" y="800" text-anchor="middle" font-family="SF Pro Display, Helvetica Neue, Helvetica, Arial, sans-serif"
        font-size="470" font-weight="500" fill="#202124">$DAY</text>
</svg>
SVG_EOF

qlmanage -t -s 1024 -o "$WORK" "$WORK/icon.svg" >/dev/null 2>&1
[ -f "$WORK/icon.svg.png" ] || { echo "Could not render the icon."; exit 1; }
SET="$WORK/icon.iconset"; mkdir "$SET"
for s in 16 32 128 256 512; do
  sips -z $s $s "$WORK/icon.svg.png" --out "$SET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$WORK/icon.svg.png" --out "$SET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$SET" -o "$WORK/app.icns"
cp "$WORK/app.icns" "$APP/Contents/Resources/app.icns"
touch "$APP"
echo "Icon updated: $DOW $DAY"
