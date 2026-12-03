#!/bin/bash
# T5: from scratch with the installer. Install the MSI (per user), start the installed app, let the Welcome step download firefoxpwa and Firefox,
# reach the Google sign-in step (nothing is signed in), quit, uninstall, and check that nothing of the installer is left.
#   platforms/windows/tests/t5-install.sh <msi> <ui-driver.exe> <out-dir>
set -u; export MSYS_NO_PATHCONV=1
MSI=$(cygpath -w "$1"); UD=$2; OUT=$(cygpath -w "$3"); mkdir -p "$3"
APPDIR="$LOCALAPPDATA/Programs/Calendar Desk"
say() { echo "[$(date +%H:%M:%S)] $*"; }
say "before: app folder $([ -d "$APPDIR" ] && echo present || echo absent); firefoxpwa $([ -d "$LOCALAPPDATA/Programs/FirefoxPWA" ] && echo present || echo absent); settings $([ -d "$APPDATA/CalendarDesk" ] && echo present || echo absent)"
msiexec /i "$MSI" /qn /norestart LAUNCH_AFTER_INSTALL=0; say "msiexec /i exit $? (no administrator prompt)"
say "installed: $(ls "$APPDIR" | wc -l) files; start menu entry: $(ls "$APPDATA/Microsoft/Windows/Start Menu/Programs" | grep -c '^Calendar Desk.lnk')"
( "$APPDIR/CalendarDesk.exe" >/dev/null 2>&1 & ); sleep 4
"$UD" wait "Welcome to Calendar Desk" 15000 && "$UD" window-shot "Welcome to Calendar Desk" "$OUT/t5-1-welcome-install.png"
"$UD" click "Welcome to Calendar Desk" "Install"
for i in $(seq 1 40); do sleep 6; if "$UD" elements "Welcome to Calendar Desk" 2>/dev/null | grep -q "sign in to Google"; then say "Welcome reached the sign-in step after about $((i*6)) s"; break; fi; done
"$UD" window-shot "Welcome to Calendar Desk" "$OUT/t5-2-welcome-signin.png"
"$UD" elements "Welcome to Calendar Desk" | grep -E "Text|Button" | head -8
say "firefoxpwa: $([ -f "$LOCALAPPDATA/Programs/FirefoxPWA/firefoxpwa.exe" ] && echo installed || echo missing); Firefox runtime: $([ -f "$APPDATA/firefoxpwa/runtime/firefox.exe" ] && echo installed || echo missing); Calendar window set up: $(grep -c 'calendar.google.com' "$APPDATA/firefoxpwa/config.json" 2>/dev/null)"
sed 's/\x1b\[[0-9;]*m//g' "$APPDATA/CalendarDesk/CalendarDesk-install.log" | grep -E "Checked|Downloading|Installing" | head -5
say "-- quit with a real click on the tray icon, then uninstall"
"$UD" tray-click left; sleep 1.5; "$UD" menu-click "Quit Calendar Desk"; sleep 3
say "CalendarDesk.exe running after Quit: $(tasklist /FI 'IMAGENAME eq CalendarDesk.exe' /NH | grep -c CalendarDesk.exe)"
msiexec /x "$MSI" /qn /norestart; say "msiexec /x exit $?"
sleep 14; say "after uninstall: app folder $([ -d "$APPDIR" ] && echo LEFT || echo gone); start menu entries with Calendar Desk in the name: $(ls "$APPDATA/Microsoft/Windows/Start Menu/Programs" | grep -c -i 'Calendar Desk')"
say "settings folder $([ -d "$APPDATA/CalendarDesk" ] && echo LEFT || echo gone); firefoxpwa folder $([ -d "$LOCALAPPDATA/Programs/FirefoxPWA" ] && echo LEFT || echo gone); firefoxpwa data $([ -d "$APPDATA/firefoxpwa" ] && echo LEFT || echo gone)"
say "registry: HKCU Manly Beach Labs key $(reg query 'HKCU\Software\Manly Beach Labs' >/dev/null 2>&1 && echo LEFT || echo gone); Run entry $(reg query 'HKCU\Software\Microsoft\Windows\CurrentVersion\Run' 2>/dev/null | grep -c CalendarDesk); web app entry $(reg query 'HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall' 2>/dev/null | grep -c FFPWA)"
