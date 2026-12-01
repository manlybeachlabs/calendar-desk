#!/bin/bash
# Golden-file tests for the calendar parsing and the menu text. No network, no Google account needed.
#   Tests/run.sh            build (if needed) and compare against Tests/expected/*
#   UPDATE=1 Tests/run.sh   rewrite Tests/expected/* from the current output (review the diff!)
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release >/dev/null
BIN=.build/release/NextCal
export NEXTCAL_ICS_FILE="$PWD/Tests/fixtures/sample.ics" NEXTCAL_TZ=Asia/Ho_Chi_Minh
fail=0

check() {   # name, command...
  local name=$1; shift
  local actual; actual=$("$@")
  if [ "${UPDATE:-0}" = 1 ]; then printf '%s\n' "$actual" > "Tests/expected/$name.txt"; echo "updated  $name"; return; fi
  if diff <(printf '%s\n' "$actual") "Tests/expected/$name.txt" >/dev/null; then echo "ok       $name"
  else echo "FAILED   $name"; diff <(printf '%s\n' "$actual") "Tests/expected/$name.txt" | head -20; fail=1; fi
}

at() { NEXTCAL_NOW="$1" "${@:2}"; }

check dump-tue-1-dec        at 2026-12-01T09:00:00+07:00 "$BIN" --dump
check dump-thu-10-dec       at 2026-12-10T08:00:00+07:00 "$BIN" --dump      # weekly rule keeps going, monthly one does not
check dump-first-tue-jan    at 2027-01-05T08:00:00+07:00 "$BIN" --dump      # first Tuesday of the month
check menu-0900             at 2026-12-01T09:00:00+07:00 "$BIN" --menu
check menu-1020-running     at 2026-12-01T10:20:00+07:00 "$BIN" --menu      # finished meetings are hidden
check menu-1730-nothing-left at 2026-12-01T17:30:00+07:00 "$BIN" --menu     # "No more meetings today"
exit $fail
