#!/bin/bash
# T1 and T3 with real input on this PC: a real click on our tray icon opens the menu (pictures light and dark), and the tray icon changes at minute 1
# and minute 0 until it is clicked. Made-up meetings only. Pictures hold only Calendar Desk's own menu and own icon.
#   apps/windows/tests/gui-t1-t3.sh <CalendarDesk.exe> <UiDriver.exe> <out-dir>
set -u; export MSYS_NO_PATHCONV=1
EXE=$1; UD=$2; OUTU=$3; mkdir -p "$OUTU"; OUT=$(cygpath -w "$OUTU")
FX="$(cd "$(dirname "$0")/../../../shared/tests/fixtures" && pwd -W)"
say() { echo "[$(date +%H:%M:%S)] $*"; }
start() {  # theme ics now [clock] ; sets H
  H=$(mktemp -d); local hw; hw=$(cygpath -w "$H")
  [ -n "${4:-}" ] && printf '{"coverScreen": false, "coverScreenChosen": true, "remindMinutes": -1}' > "$H/reminders.json"
  ( NEXTCAL_THEME=$1 NEXTCAL_FAKE_SETUP=done NEXTCAL_HOME="$hw" NEXTCAL_ICS_FILE="$FX/$2" NEXTCAL_NOW=$3 NEXTCAL_TZ=Asia/Ho_Chi_Minh NEXTCAL_LOCALE=en_GB \
    NEXTCAL_NO_LOGIN_ITEM=1 NEXTCAL_OPEN_LOG="$hw\open.log" "$EXE" --tray-only --backdrop $([ "$1" = dark ] && echo --dark) >/dev/null 2>&1 & ); sleep 3
}
stop() { taskkill /F /IM CalendarDesk.exe >/dev/null 2>&1; sleep 1; }

for theme in $([ -n "${ONLY_T3:-}" ] && echo "" || echo light dark); do
  start $theme sample.ics 2026-12-01T09:00:00+07:00
  say "T1 $theme: real click on the tray icon"
  "$UD" tray-click left; sleep 1.6
  "$UD" menu-shot "$OUT\t1-menu-real-$theme.png" && say "picture t1-menu-real-$theme.png"
  "$UD" menu-items > "$OUTU/t1-menu-items-$theme.txt"
  "$UD" menu-click "1:1 with Sam" join; sleep 1; "$UD" tray-click left; sleep 1.6; "$UD" menu-click "Planning review"; sleep 1; "$UD" tray-click left; sleep 1.6; "$UD" menu-click "Roadmap Q1.pdf"; sleep 1
  say "what the clicks opened:"; sed 's/^/    /' "$H/open.log"; cp "$H/open.log" "$OUTU/t1-clicks-$theme.txt"
  stop
done

say "T3: tray signal with made-up meetings (clock starts 09:57:50, notice and full screen off for this run: the tray signal works on its own and nothing covers the icon)"
start light reminders-solo.ics 2026-12-01T09:57:50+07:00 free
"$UD" tray-icon-shot "$OUT\t3-tray-1-normal.png" 6 | sed 's/^/  /'
sleep 80;  say "09:59:10 minute 1 (glow)"; "$UD" tray-icon-shot "$OUT\t3-tray-2-minute1-glow.png" 6 | sed 's/^/  /'
sleep 55;  say "10:00:05 minute 0 (red)";  "$UD" tray-icon-shot "$OUT\t3-tray-3-minute0-red.png" 6 | sed 's/^/  /'
say "real click on the tray icon: the signal stops"; "$UD" tray-click left; sleep 1.5; "$UD" key ESC; sleep 1.5
"$UD" tray-icon-shot "$OUT\t3-tray-4-after-click.png" 6 | sed 's/^/  /'
stop
