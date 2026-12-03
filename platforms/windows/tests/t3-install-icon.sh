#!/bin/bash
# From scratch with the installer, then the date icon across midnight: install the MSI (per user), start the installed app on a clock that
# reaches midnight in about 100 seconds, let the welcome step set everything up, open the Calendar window (nothing is signed in), then watch the
# taskbar button: title, name, and the second the weekday and day change after midnight. A second pass shows the light taskbar theme.
# Then quit, uninstall, and list what is left.
#   platforms/windows/tests/t3-install-icon.sh <msi> <ui-driver.exe> <out-dir>
set -u; export MSYS_NO_PATHCONV=1
MSI=$(cygpath -w "$1"); UD=$2; OUTU=$3; mkdir -p "$OUTU"; OUT=$(cygpath -w "$OUTU")
APPDIR="$LOCALAPPDATA/Programs/Calendar Desk"
START="$APPDATA/Microsoft/Windows/Start Menu/Programs"
say() { echo "[$(date +%H:%M:%S)] $*"; }
nowstr() { python -c "
import datetime as d,sys
secs=float(sys.argv[1])   # fake time = midnight minus this many seconds from now
t=d.datetime.now(d.timezone(d.timedelta(hours=7))); mid=(t+d.timedelta(seconds=secs)).replace(microsecond=0)
print((mid-d.timedelta(seconds=secs)).strftime('%Y-%m-%dT%H:%M:%S+07:00'))" "$1"; }
# a fake date that is 'secs' before midnight of a made-up day (the date 2026-12-03 for before, 12-04 after)
fake() { echo "2026-12-03T$(python -c "
import datetime as d,sys
s=86400-int(sys.argv[1]);print('%02d:%02d:%02d'%(s//3600,s%3600//60,s%60))" "$1")+07:00"; }

say "before: app folder $([ -d "$APPDIR" ] && echo present || echo absent); firefoxpwa $([ -d "$LOCALAPPDATA/Programs/FirefoxPWA" ] && echo present || echo absent); settings $([ -d "$APPDATA/CalendarDesk" ] && echo present || echo absent); web app data $([ -d "$APPDATA/firefoxpwa" ] && echo present || echo absent)"
ls "$START" > "$OUTU/start-menu-before.txt"
msiexec /i "$MSI" /qn /norestart LAUNCH_AFTER_INSTALL=0; say "msiexec /i exit $? (no administrator prompt)"
say "installed: $(ls "$APPDIR" | wc -l) files; Start menu folder: $(ls "$START/Calendar Desk" 2>/dev/null)"
export NEXTCAL_NO_LOGIN_ITEM=1
( "$APPDIR/CalendarDesk.exe" >/dev/null 2>&1 & ); sleep 4
"$UD" wait "Welcome to Calendar Desk" 15000 && "$UD" window-shot "Welcome to Calendar Desk" "$OUT\t3-1-welcome-install.png"
"$UD" click "Welcome to Calendar Desk" "Install"
for i in $(seq 1 60); do sleep 4; if "$UD" elements "Welcome to Calendar Desk" 2>/dev/null | grep -q "sign in to Google"; then say "Welcome reached the sign-in step"; break; fi; done
"$UD" window-shot "Welcome to Calendar Desk" "$OUT\t3-2-welcome-signin.png"
say "firefoxpwa: $([ -f "$LOCALAPPDATA/Programs/FirefoxPWA/firefoxpwa.exe" ] && echo installed || echo missing); Firefox engine: $(find "$APPDATA/firefoxpwa/runtime" -name firefox.exe 2>/dev/null | wc -l)"
"$UD" click "Welcome to Calendar Desk" "Sign In to Google…"; sleep 12
SITE=$(grep -o '"sites":{"[0-9A-Z]*"' "$APPDATA/firefoxpwa/config.json" | grep -o '[0-9A-Z]\{26\}')
say "Calendar window site: $SITE"
"$UD" pwa-window "$SITE" | tee "$OUTU/3-window-title.txt"
"$UD" taskbar-buttons "Calendar Desk" | tee "$OUTU/3-taskbar-button.txt"
say "Start menu now: $(ls "$START" | grep -i 'calendar desk' | tr '\n' '|')"
say "restart the app on a made-up clock that reaches midnight in 100 seconds (the Calendar window stays open)"
taskkill /F /IM CalendarDesk.exe >/dev/null 2>&1; sleep 2
export NEXTCAL_TZ=Asia/Ho_Chi_Minh NEXTCAL_NOW=$(fake 100) NEXTCAL_TASKBAR_THEME=dark
say "clock of the app starts at $NEXTCAL_NOW"; LAUNCH=$(date +%s)
( "$APPDIR/CalendarDesk.exe" >/dev/null 2>&1 & ); sleep 3
say "now watch the taskbar button until the date changes (midnight is at launch + 100 s)"
RECT=$("$UD" taskbar-buttons "Calendar Desk" | grep firefoxpwa | awk -F'|' '{print $3}' | tr ',' ' ')
set -- $RECT; X=$1; Y=$2; W=$3; H=$4
prev=""; first=""
while [ $(( $(date +%s) - LAUNCH )) -lt 130 ]; do
  "$UD" shot "$OUT\\cur.png" $X $Y $W $H; h=$(md5sum "$OUTU/cur.png" | cut -c1-8); t=$(( $(date +%s) - LAUNCH ))
  if [ "$h" != "$prev" ]; then say "button picture changed at launch+${t}s ($h)"; cp "$OUTU/cur.png" "$OUTU/3-button-t$t.png"; prev=$h; fi
done
grep "date icon" "$APPDATA/CalendarDesk/manly-calendar.log" | sed 's/^/    /' | tee "$OUTU/3-date-icon-log.txt"
"$UD" taskbar-buttons "Calendar Desk"
"$UD" shot "$OUT\\3-taskbar-after-midnight-dark.png" $((X-300)) $((Y-10)) 700 100
say "-- second pass: light taskbar theme, same clock logic"
taskkill /F /IM CalendarDesk.exe >/dev/null 2>&1; sleep 2
export NEXTCAL_TASKBAR_THEME=light NEXTCAL_NOW=$(fake 60); LAUNCH=$(date +%s)
( "$APPDIR/CalendarDesk.exe" >/dev/null 2>&1 & ); sleep 5
"$UD" shot "$OUT\\3-taskbar-before-midnight-light.png" $((X-300)) $((Y-10)) 700 100
sleep $(( 75 - ( $(date +%s) - LAUNCH ) )); "$UD" shot "$OUT\\3-taskbar-after-midnight-light.png" $((X-300)) $((Y-10)) 700 100
grep "date icon" "$APPDATA/CalendarDesk/manly-calendar.log" | tail -3 | sed 's/^/    /'
unset NEXTCAL_TASKBAR_THEME NEXTCAL_NOW NEXTCAL_TZ
say "-- quit with a real click on the tray icon, then uninstall"
"$UD" tray-click left; sleep 1.5; "$UD" menu-click "Quit Calendar Desk"; sleep 4
say "CalendarDesk.exe running after Quit: $(tasklist /FI 'IMAGENAME eq CalendarDesk.exe' /NH | grep -c CalendarDesk.exe); Calendar window processes: $(tasklist /FI 'IMAGENAME eq firefox.exe' /NH | grep -c firefox.exe)"
msiexec /x "$MSI" /qn /norestart; say "msiexec /x exit $?"
sleep 20
say "after uninstall: app folder $([ -d "$APPDIR" ] && echo LEFT || echo gone); Start menu entries with Calendar Desk in the name: $(ls "$START" | grep -c -i 'calendar desk')"
say "settings folder $([ -d "$APPDATA/CalendarDesk" ] && echo LEFT || echo gone); firefoxpwa folder $([ -d "$LOCALAPPDATA/Programs/FirefoxPWA" ] && echo LEFT || echo gone); firefoxpwa data $([ -d "$APPDATA/firefoxpwa" ] && echo LEFT || echo gone)"
say "registry: HKCU Manly Beach Labs key $(reg query 'HKCU\Software\Manly Beach Labs' >/dev/null 2>&1 && echo LEFT || echo gone); Run entry $(reg query 'HKCU\Software\Microsoft\Windows\CurrentVersion\Run' 2>/dev/null | grep -c CalendarDesk); web app entries (this one) $(reg query 'HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall' 2>/dev/null | grep -c "FFPWA-$SITE")"
ls "$START" > "$OUTU/start-menu-after.txt"; diff "$OUTU/start-menu-before.txt" "$OUTU/start-menu-after.txt" && say "Start menu: same as before"
