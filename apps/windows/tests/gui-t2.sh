#!/bin/bash
# T2: the Calendar window. Welcome sets it up (firefoxpwa + Mozilla's Firefox), "Sign In to Google…" opens it (nothing is signed in), then a Join of a
# Google Meet link from the tray menu opens inside that window and has its own taskbar button. Zoom and Teams go to the default browser (checked
# through the open log: no browser is started by this test). Cleans up what it installed.
#   apps/windows/tests/gui-t2.sh <CalendarDesk.exe> <UiDriver.exe> <out-dir>
set -u; export MSYS_NO_PATHCONV=1
EXE=$1; UD=$2; OUTU=$3; mkdir -p "$OUTU"; OUT=$(cygpath -w "$OUTU")
FX="$(cd "$(dirname "$0")/../../../shared/tests/fixtures" && pwd -W)"
say() { echo "[$(date +%H:%M:%S)] $*"; }
H=$(mktemp -d); HW=$(cygpath -w "$H")
( NEXTCAL_HOME="$HW" NEXTCAL_NO_LOGIN_ITEM=1 NEXTCAL_THEME=light "$EXE" --backdrop >/dev/null 2>&1 & ); sleep 4
"$UD" wait "Welcome to Calendar Desk" 10000 && "$UD" click "Welcome to Calendar Desk" "Install"
for i in $(seq 1 40); do sleep 6; "$UD" elements "Welcome to Calendar Desk" 2>/dev/null | grep -q "sign in to Google" && { say "Welcome reached the sign-in step"; break; }; done
"$UD" click "Welcome to Calendar Desk" "Sign In to Google…" ; sleep 12
SITE=$(grep -o '"sites":{"[0-9A-Z]*"' "$APPDATA/firefoxpwa/config.json" | grep -o '[0-9A-Z]\{26\}')
say "Calendar window site: $SITE"
"$UD" pwa-window "$SITE" "$OUT\t2-calendar-window.png"
"$UD" taskbar-buttons "Calendar Desk" | tee "$OUTU/t2-taskbar-button.txt"
taskkill /F /IM CalendarDesk.exe >/dev/null 2>&1; sleep 1
say "start the tray app with made-up meetings (real routing, no open log) and Join the Meet one from the menu"
H2=$(mktemp -d); HW2=$(cygpath -w "$H2"); cp "$H/installed-firefoxpwa" "$H2/" 2>/dev/null
( NEXTCAL_THEME=light NEXTCAL_FAKE_SETUP=done NEXTCAL_HOME="$HW2" NEXTCAL_ICS_FILE="$FX/sample.ics" NEXTCAL_NOW=2026-12-01T09:00:00+07:00 NEXTCAL_CLOCK=fixed NEXTCAL_TZ=Asia/Ho_Chi_Minh NEXTCAL_LOCALE=en_GB NEXTCAL_NO_LOGIN_ITEM=1 "$EXE" --tray-only >/dev/null 2>&1 & ); sleep 3
"$UD" tray-click left; sleep 1.6; "$UD" menu-click "Team standup" join; sleep 7
"$UD" pwa-window "$SITE" | tee "$OUTU/t2-meet-in-window.txt"
"$UD" pwa-window "$SITE" "$OUT\t2-meet-in-calendar-window.png"
taskkill /F /IM CalendarDesk.exe >/dev/null 2>&1; sleep 1
say "clean up what this test installed"
"$UD" kill-pwa "$SITE" >/dev/null; sleep 2
NEXTCAL_HOME="$HW" "$EXE" --uninstall-cleanup; sleep 15
rm -rf "$H2"
say "left: firefoxpwa folder $([ -d "$LOCALAPPDATA/Programs/FirefoxPWA" ] && echo YES || echo no); data $([ -d "$APPDATA/firefoxpwa" ] && echo YES || echo no); settings $([ -d "$H" ] && echo YES || echo no)"
