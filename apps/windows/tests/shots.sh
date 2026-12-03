#!/bin/bash
# Real pictures of Calendar Desk's own windows on this PC (a backdrop of its own behind each, so no other window is ever in a picture).
#   platforms/windows/tests/shots.sh <exe> <out-dir>
# Made-up meetings only (Tests/fixtures of the Mac repo); a fresh settings folder per picture; nothing signs in anywhere.
set -u
EXE=${1:?exe}; OUT=${2:?out dir}; mkdir -p "$OUT"
FX="$(cd "$(dirname "$0")/../../../Tests/fixtures" && pwd -W 2>/dev/null || pwd)"
shot() {   # name what theme now delay ics [extra args]
  local name=$1 what=$2 theme=$3 now=$4 delay=$5 ics=$6; shift 6
  local h; h=$(mktemp -d)
  NEXTCAL_TOPMOST=1 NEXTCAL_THEME=$theme NEXTCAL_FAKE_SETUP=done NEXTCAL_HOME="$(cygpath -w "$h" 2>/dev/null || echo "$h")" NEXTCAL_ICS_FILE="$FX/$ics" NEXTCAL_NOW=$now \
    NEXTCAL_TZ=Asia/Ho_Chi_Minh NEXTCAL_LOCALE=en_GB NEXTCAL_NO_LOGIN_ITEM=1 NEXTCAL_OPEN_LOG="$(cygpath -w "$h/open.log" 2>/dev/null || echo "$h/open.log")" \
    "$EXE" --capture "$what" "$OUT/$name.png" "$delay" $([ "$theme" = dark ] && echo --dark) "$@"
  rm -rf "$h"
}
for theme in light dark; do
  shot "t1-menu-$theme"        menu     $theme 2026-12-01T09:00:00+07:00 2500 sample.ics
  shot "t3-notice-$theme"      notice   $theme 2026-12-01T09:57:50+07:00 14000 reminders-solo.ics
  shot "t3-fullscreen-$theme"  full     $theme 2026-12-01T09:59:55+07:00 9000 reminders-solo.ics
  shot "settings-$theme"       settings $theme 2026-12-01T09:00:00+07:00 2500 sample.ics
  shot "welcome-install-$theme" welcome $theme 2026-12-01T09:00:00+07:00 2500 sample.ics
  shot "welcome-signin-$theme" welcome-signin $theme 2026-12-01T09:00:00+07:00 2500 sample.ics
done
