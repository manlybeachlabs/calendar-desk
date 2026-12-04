#!/bin/bash
# Golden-file tests for the calendar parsing and the menu text. No network, no Google account needed.
#   apps/macos/Tests/run.sh   build (if needed) and compare against shared/tests/expected/* (works from any folder)
#   UPDATE=<name> apps/macos/Tests/run.sh   rewrite ONE golden (shared/tests/expected/<name>.txt) from the current output (review the diff!)
#   UPDATE=1 apps/macos/Tests/run.sh   rewrite ALL goldens (prints a warning; prefer UPDATE=<name>)
# The suite never touches the real home folder: HOME and NEXTCAL_HOME are scratch folders for the whole run (the last check fails
# when anything appears in the scratch HOME).
set -euo pipefail
cd "$(dirname "$0")/.."   # apps/macos, the Swift package root: every path below is relative to it (or to $ROOT, the repo root)
export ROOT=$(cd ../.. && pwd)
EXPECTED=$ROOT/shared/tests/expected   # the goldens: the Mac writes them, the C# core tests reproduce a subset
FIXTURES=$ROOT/shared/tests/fixtures
swift build -c release >/dev/null
BIN=.build/release/CalendarDesk
# From here on HOME and NEXTCAL_HOME are scratch folders (after the build, which needs the real HOME for its caches).
SCRATCH=$(mktemp -d); trap 'rm -rf "$SCRATCH"' EXIT
REAL_HOME_BEFORE_SCRATCH=$HOME
export HOME="$SCRATCH/home" NEXTCAL_HOME="$SCRATCH/settings"; mkdir -p "$HOME" "$NEXTCAL_HOME"
[ "${UPDATE:-0}" = 1 ] && echo "WARNING: UPDATE=1 rewrites ALL goldens; use UPDATE=<name> to rewrite one" >&2
export NEXTCAL_ICS_FILE="$FIXTURES/sample.ics" NEXTCAL_TZ=Asia/Ho_Chi_Minh NEXTCAL_LOCALE=en_GB   # en_GB: 24-hour times whatever the Mac is set to
# the menu's row heights of macOS 15 (the running app measures them; macOS 27 has 24 pt rows): the goldens are the same on every macOS
export NEXTCAL_MENU_ROWS=21,28,22,8
fail=0

check() {   # name, command...
  local name=$1; shift
  # a command that fails still has its output compared (and the run goes on): under set -e a failing command used to end the
  # whole run quietly, so the checks after it were never run and nothing said FAILED
  # the shared settings folder never keeps a saved meetings list from an earlier check (`--menu` saves one): each check starts without it;
  # the offline checks below use a settings folder of their own, so a second process there is a "restart"
  rm -f "$NEXTCAL_HOME/saved-meetings.json"
  local actual rc=0; actual=$("$@") || rc=$?
  [ "$rc" = 0 ] || actual="$actual"$'\n'"(exit status $rc)"
  if [ "${UPDATE:-0}" = 1 ] || [ "${UPDATE:-0}" = "$name" ]; then printf '%s\n' "$actual" > "$EXPECTED/$name.txt"; echo "updated  $name"; return; fi
  if diff <(printf '%s\n' "$actual") "$EXPECTED/$name.txt" >/dev/null; then echo "ok       $name"
  else echo "FAILED   $name"; diff <(printf '%s\n' "$actual") "$EXPECTED/$name.txt" | head -20 || true; fail=1; fi
}

at() { NEXTCAL_NOW="$1" "${@:2}"; }

check dump-tue-1-dec        at 2026-12-01T09:00:00+07:00 "$BIN" --dump
check dump-thu-10-dec       at 2026-12-10T08:00:00+07:00 "$BIN" --dump      # weekly rule keeps going, monthly one does not
check dump-first-tue-jan    at 2027-01-05T08:00:00+07:00 "$BIN" --dump      # first Tuesday of the month
check menu-0900             at 2026-12-01T09:00:00+07:00 "$BIN" --menu
check menu-1020-running     at 2026-12-01T10:20:00+07:00 "$BIN" --menu      # finished meetings are hidden
check menu-1730-nothing-left at 2026-12-01T17:30:00+07:00 "$BIN" --menu     # "No more meetings today"

# Idle icon (no meeting left today): umbrella from 05:00 to 19:00, moon with stars otherwise, never any text.
# Saturday 5 Dec 2026 has no events in the sample calendar, so nothing is left at any hour.
idle_rule() {
  for t in 04:59 05:00 07:00 12:00 18:59 19:00 23:00; do
    echo "$t $(at "2026-12-05T$t:00+07:00" "$BIN" --menu | sed -n '1,3p' | tr '\n' ' ')"
  done
}
check idle-icon             idle_rule
check brand-links           "$BIN" --brand-links                          # every link to Manly Beach Labs, with its utm_ tags
# Calendar app setup: the steps and commands only (--dry-run changes nothing), with fake folders and a fake firefoxpwa path.
setup_dry_run() {
  NEXTCAL_PWA_DIR=/nonexistent-manly-calendar-test/firefoxpwa NEXTCAL_APPS_DIR=/nonexistent-manly-calendar-test/Applications \
    NEXTCAL_FIREFOXPWA=/test/bin/firefoxpwa NEXTCAL_NOW=2026-12-01T09:00:00+07:00 "$BIN" --setup-calendar-app --dry-run
}
check setup-dry-run         setup_dry_run
# First-run window: every visible string per stage, for several results of the requirements check and of the free-space check
# (nothing is installed or run). The tiles are exactly the missing items; no sizes appear anywhere.
first_run_text() {
  for d in ready "missing:brew,clt,firefoxpwa,runtime" "missing:firefoxpwa,runtime" "missing:runtime"; do
    echo "== NEXTCAL_FAKE_DEPS=$d"; NEXTCAL_FAKE_FREE_SPACE=ok NEXTCAL_FAKE_DEPS=$d "$BIN" --first-run-text || true
  done
  echo "== NEXTCAL_FAKE_DEPS=missing:brew,clt,firefoxpwa,runtime NEXTCAL_FAKE_FREE_SPACE=low"
  NEXTCAL_FAKE_FREE_SPACE=low NEXTCAL_FAKE_DEPS=missing:brew,clt,firefoxpwa,runtime "$BIN" --first-run-text || true
}
check first-run-text        first_run_text
# no text is cut off: each Welcome stage (tiles shown for all four missing items) and the Settings page, text height vs box height
clipping() {
  for d in ready "missing:brew,clt,firefoxpwa,runtime"; do
    echo "== NEXTCAL_FAKE_DEPS=$d"; NEXTCAL_FAKE_FREE_SPACE=ok NEXTCAL_FAKE_DEPS=$d "$BIN" --clipping || echo "(exit $?)"
  done
}
check clipping              clipping
if clipping | grep -q CLIPPED; then echo "FAILED   clipping-none-cut-off"; fail=1; else echo "ok       clipping-none-cut-off"; fi
# text budget: 45 visible words in the install stages, 20 in the others (the mode prints OVER BUDGET otherwise)
if first_run_text | grep -q "OVER BUDGET"; then echo "FAILED   first-run-text-budget"; fail=1; else echo "ok       first-run-text-budget"; fi
# no sizes and no paths in the window: no GB or MB, no slash, no digits at all in the text of any stage
if first_run_text | grep -vE "^(==|requirements missing|free space|   visible words)" | grep -qE "[0-9]|GB|MB|/"; then echo "FAILED   first-run-text-no-sizes-no-paths"; fail=1; else echo "ok       first-run-text-no-sizes-no-paths"; fi
# Settings & More page: every visible string, 70-word budget, no slash or path in any string; the login item shows OFF by default
settings_text() { NEXTCAL_NO_LOGIN_ITEM=1 NEXTCAL_HOME=/nonexistent-manly-calendar-test/home "$BIN" --settings-text || true; }
check settings-text         settings_text
if settings_text | grep -qE "OVER BUDGET|PATH IN TEXT"; then echo "FAILED   settings-text-budget"; fail=1; else echo "ok       settings-text-budget"; fi

# The Terminal install script: header, structure, syntax, idempotency, last line. Fake folders; the real install is never run.
install_script_header() {
  NEXTCAL_HOME=/nonexistent-manly-calendar-test/home NEXTCAL_PWA_DIR=/nonexistent-manly-calendar-test/firefoxpwa NEXTCAL_FAKE_DEPS=missing:clt,brew,firefoxpwa,runtime "$BIN" --print-install-script | sed -n '1,12p;$p'
}
check install-script-header install_script_header

install_script_run() {
  local t; t=$(mktemp -d); mkdir -p "$t/bin" "$t/pwa" "$t/home"
  # fake tools, found first on PATH: brew and firefoxpwa exist; `firefoxpwa runtime install` creates the engine folder
  printf '#!/bin/bash\necho fake brew "$@"\n' > "$t/bin/brew"
  printf '#!/bin/bash\nif [ "$1 $2" = "runtime install" ]; then echo "fake: downloading the engine"; mkdir -p "%s/runtime/Firefox.app"; fi\n' "$t/pwa" > "$t/bin/firefoxpwa"
  printf '#!/bin/bash\necho "fake open $*" >> "%s/open.log"\n' "$t" > "$t/bin/open"
  printf '#!/bin/bash\necho staff admin\n' > "$t/bin/id"       # the script's admin check and network check must not depend on this Mac
  # fake curl: the resolved address, the size header, a 1000-byte download; anything else just succeeds. Fake hdiutil: the file cannot be attached.
  cat > "$t/bin/curl" <<'CURL'
#!/bin/bash
case "$*" in
  *url_effective*) printf 'https://example.invalid/firefox.dmg' ;;
  *) case "$1" in
       -sIL) printf 'HTTP/2 200\r\ncontent-length: 1000\r\n\r\n' ;;
       -fsSL) while [ $# -gt 0 ]; do [ "$1" = -o ] && head -c 1000 /dev/zero > "$2"; shift; done ;;
     esac ;;
esac
exit 0
CURL
  printf '#!/bin/bash\nexit 1\n' > "$t/bin/hdiutil"
  chmod +x "$t/bin/"*
  NEXTCAL_HOME="$t/home" NEXTCAL_PWA_DIR="$t/pwa" NEXTCAL_FAKE_DEPS=missing:runtime "$BIN" --print-install-script > "$t/install.command"
  echo "bash -n: $(bash -n "$t/install.command" && echo ok)"
  echo "header lists: $(grep -c '^#   - ' "$t/install.command") item(s)"
  echo "waits for the Command Line Tools at most: $(grep -E 'waited" -ge' "$t/install.command" | grep -oE -e '-ge [0-9]+' | head -1 | cut -d' ' -f2) seconds, then stops"
  for w in 'sudo -v' 'NONINTERACTIVE=1' 'pgrep' '.step' '.failed' 'softwareupdate' 'hdiutil attach' 'firefoxpwa runtime install'; do echo "script contains $w: $(grep -cF -e "$w" "$t/install.command" | sed 's/^[1-9][0-9]*$/yes/;s/^0$/NO/')"; done
  echo "last line: $(tail -n 1 "$t/install.command" | sed 's/^ *//')"
  for run in 1 2; do
    echo "== run $run"
    mkdir -p "$t/h"; HOME="$t/h" PATH="$t/bin:/usr/bin:/bin" bash "$t/install.command" 2>&1 | grep -E '^(Setting up|Step|All set|That did)'
    echo "marker removed at the end: $([ -e "$t/home/CalendarDesk-install.running" ] && echo no || echo yes)"
    echo "step marker at the end: $(cat "$t/home/CalendarDesk-install.step"); failed marker: $([ -e "$t/home/CalendarDesk-install.failed" ] && echo yes || echo no)"
  done
  echo "returned to the app: $(cat "$t/open.log")"
  rm -rf "$t"
}
check install-script-run    install_script_run
# Live-mode safeguards (no network: NEXTCAL_FAKE_HTTP_STATUS answers each live poll). A fresh settings folder per scenario.
live_sim() {   # statuses, polls, step seconds, trigger, with-address(0/1), live updates switched off (0/1)
  local t; t=$(mktemp -d)
  [ "$5" = 1 ] && printf '%s' "$FIXTURES/sample.ics" > "$t/ics-url.txt"
  [ "${6:-0}" = 1 ] && printf 'off\n' > "$t/live-updates"
  NEXTCAL_ICS_FILE= NEXTCAL_HOME="$t" NEXTCAL_NOW=2026-12-01T09:00:00+07:00 NEXTCAL_FAKE_HTTP_STATUS="$1" env -u NEXTCAL_ICS_FILE "$BIN" --live-sim "$2" "$3" "$4"
  rm -rf "$t"
}
live_scenarios() {
  echo "== three refusals (401) without an address: pause for an hour, then try again and recover (200)"; live_sim 401,401,401,200 16 300 timer 0
  echo "== too many requests (429) with an address: the address takes over, then the pause line"; live_sim 429 5 300 timer 1
  echo "== a success in between resets the count: never pauses"; live_sim 401,401,200,401,401,200 6 300 timer 0
  echo "== other failures (500) never count: never pauses"; live_sim 500 5 300 timer 0
  echo "== after the pause one more refusal (403) pauses again at once"; live_sim 401,401,401,403,200 18 300 timer 0 | grep -v 'not asked'
  echo "== Live updates switched off in Settings, no address: Google is never called, plain line"; live_sim 200 3 300 timer 0 1
  echo "== Live updates switched off, with an address: the address is used, Google is never called"; live_sim 200 3 300 timer 1 1
  echo "== menu opens every 30 seconds: at most one poll a minute"; live_sim 200 9 30 menu 0
}
check live-guard            live_scenarios

# Every status sentence fits the menu (44 characters at most) and is plain
status_lines() { "$BIN" --status-lines || true; }
check status-lines          status_lines
if status_lines | grep -q "TOO LONG"; then echo "FAILED   status-lines-length"; fail=1; else echo "ok       status-lines-length"; fi

# The status line never shows a raw error or a path: a calendar file that does not exist, and one that is not a calendar.
bad_ics() {
  local t; t=$(mktemp -d); printf 'this is not a calendar\n' > "$t/not-a-calendar.ics"
  for f in "$t/missing.ics" "$t/not-a-calendar.ics"; do
    NEXTCAL_HOME="$t/home" NEXTCAL_ICS_FILE="$f" NEXTCAL_NOW=2026-12-01T09:00:00+07:00 "$BIN" --menu | sed -n '1,3p'
    echo "-- the detail is in the log, not in the menu: log mentions the file: $(grep -c "$(basename "$f")" "$t/home/manly-calendar.log")"
  done
  rm -rf "$t"
}
check status-line-plain     bad_ics
if bad_ics | grep -q "/"; then echo "FAILED   status-line-has-no-path"; fail=1; else echo "ok       status-line-has-no-path"; fi

# Calendar window decision: the app is stopped only when it has no window-sized window at all (table of fixed window lists).
check window-table          "$BIN" --window-table

# Privacy: a failing private calendar address must never reach the log or any output (the error carries the address).
secret_in_log() {
  local t; t=$(mktemp -d)
  printf 'https://secretmarker.invalid/ical/SECRETMARKER-token/basic.ics\n' > "$t/ics-url.txt"
  local out; out=$(env -u NEXTCAL_ICS_FILE NEXTCAL_PWA_DIR=/nonexistent-manly-calendar-test/firefoxpwa NEXTCAL_HOME="$t" NEXTCAL_NOW=2026-12-01T09:00:00+07:00 "$BIN" --menu 2>&1 || true)
  local hits; hits=$( { printf '%s\n' "$out"; cat "$t/manly-calendar.log" 2>/dev/null; } | grep -ci 'secretmarker' || true)
  echo "log written: $([ -s "$t/manly-calendar.log" ] && echo yes || echo no)"
  echo "lines that contain the marker: $hits"
  rm -rf "$t"
}
check address-not-logged    secret_in_log

# Privacy: an old copy of the calendar feed (cache.ics) is removed at launch. (The product rule changed on 4 Dec 2026: the owner asked for the
# last good list of meetings to be kept on disk, so the menu and the reminders work offline. That list is `saved-meetings.json`, checked below:
# mode 600, no private address in it, deleted on sign-out. Nothing else keeps a copy of the calendar, and a feed copy such as cache.ics is still deleted.)
no_cache_file() {
  local t; t=$(mktemp -d); printf 'old copy\n' > "$t/cache.ics"
  NEXTCAL_HOME="$t" NEXTCAL_NOW=2026-12-01T09:00:00+07:00 "$BIN" --menu >/dev/null 2>&1 || true
  echo "cache.ics after --menu: $([ -e "$t/cache.ics" ] && echo present || echo absent)"
  rm -rf "$t"
}
check no-cache-file         no_cache_file

# ---------------------------------------------------------------------------------------------------------------------
# Offline: the last good list is kept on disk (saved-meetings.json), so after a restart without network the menu still has the meetings.
# Each scenario has a settings folder of its own; "a restart" is a second process with the same one. The private address never gets in.
OFF_NOW=2026-12-01T09:00:00+07:00
DEAD=http://127.0.0.1:9/feed.ics         # nothing listens on port 9: connection refused, as with no network
off() {   # home, now, feed, command...
  local h=$1 t=$2 feed=$3; shift 3
  NEXTCAL_HOME="$h" NEXTCAL_NOW="$t" NEXTCAL_ICS_FILE="$feed" "$@"
}
menu_top() { sed '/^  Check for Updates/,$d'; }   # the meetings and the status row, without the fixed foot
saved_info() { echo "saved-meetings.json: mode $(stat -f %Lp "$1/saved-meetings.json" 2>/dev/null || echo none), meetings: $(grep -c '"uid"' "$1/saved-meetings.json" 2>/dev/null || true)"; }
off_home() { mktemp -d "$SCRATCH/off.XXXXXX"; }

off_a() {   # a: a good read saves the list, privately; the address is not in it
  local h; h=$(off_home)
  off $h $OFF_NOW "$FIXTURES/sample.ics" "$BIN" --menu | menu_top
  saved_info $h
  echo "the feed's name or folder in the file: $(grep -ci 'sample\.ics\|fixtures' $h/saved-meetings.json || true)"
}
check offline-a-good-read    off_a
off_b() {   # b: restart with no network: the same meetings, Offline row, the bar still shows the next meeting
  local h; h=$(off_home)
  off $h $OFF_NOW "$FIXTURES/sample.ics" "$BIN" --menu >/dev/null
  off $h $OFF_NOW $DEAD "$BIN" --menu | menu_top
  echo "bar says Not connected: $(off $h $OFF_NOW $DEAD "$BIN" --menu | grep -c 'Not connected' || true)"
}
check offline-b-restart-offline off_b
off_c() {   # c: Refresh Now while offline: still listed, still Offline (the one-minute gate turns the first click away; the second goes out and fails offline)
  local h; h=$(off_home)
  off $h $OFF_NOW "$FIXTURES/sample.ics" "$BIN" --menu >/dev/null
  off $h $OFF_NOW $DEAD "$BIN" --offline-sim "start; refresh; wait 61; refresh"
}
check offline-c-refresh-offline off_c
off_d() {   # d: the network is back: Updated, no Offline row; and the retry: back at 40 s: the tries are at 30 s and 85 s (30 s, then every 55 s), so the read at 85 s finds it, 45 s after it came back
  local h; h=$(off_home)
  off $h $OFF_NOW "$FIXTURES/sample.ics" "$BIN" --menu >/dev/null
  echo "== restart, network back, a later clock"; off $h 2026-12-01T09:20:00+07:00 "$FIXTURES/sample.ics" "$BIN" --menu | menu_top | grep -E "TITLE|Updated|Offline"
  echo "== no network at the start, back after 40 seconds"; off $h $OFF_NOW $DEAD "$BIN" --offline-sim "start; wait 40; feed $FIXTURES/sample.ics; wait 30; wait 30"
}
check offline-d-network-back off_d
off_day() {   # an older list: the day name shows, and meetings that ended before today are gone
  local h; h=$(off_home)
  off $h $OFF_NOW "$FIXTURES/sample.ics" "$BIN" --menu >/dev/null
  off $h 2026-12-02T08:00:00+07:00 $DEAD "$BIN" --menu | menu_top
}
check offline-day-name       off_day
off_nothing() {   # h: nothing saved and no network: as before ("Not connected" and the plain line)
  local h; h=$(off_home)
  off $h $OFF_NOW $DEAD "$BIN" --menu | menu_top
  echo "saved file: $([ -e $h/saved-meetings.json ] && echo yes || echo no)"
}
check offline-h-nothing-saved off_nothing
off_corrupt() {   # a damaged file, and one of another version, are ignored
  local h; h=$(off_home)
  printf 'not json' > $h/saved-meetings.json; off $h $OFF_NOW $DEAD "$BIN" --menu | menu_top | sed -n '1p;/⚠︎/p'
  printf '{"version":2,"savedAt":0,"accounts":{}}' > $h/saved-meetings.json; off $h $OFF_NOW $DEAD "$BIN" --menu | menu_top | sed -n '1p;/⚠︎/p'
}
check offline-corrupt-file   off_corrupt

# e: live mode with fake answers (NEXTCAL_FAKE_HTTP_STATUS: statuses, or offline, or signedout; NEXTCAL_FAKE_HTTP_EVENTS: what a good poll brings)
offlive() {   # answers, steps
  local h; h=$(off_home)
  env -u NEXTCAL_ICS_FILE NEXTCAL_HOME=$h NEXTCAL_NOW=$OFF_NOW NEXTCAL_FAKE_HTTP_STATUS="$1" NEXTCAL_FAKE_HTTP_EVENTS="$FIXTURES/sample.ics" "$BIN" --offline-sim "$2"
}
check offline-e-live-offline-keeps  offlive 200,offline,offline,200 "start; wait 61; refresh; wait 29; wait 30; wait 31"
check offline-e-live-signed-out     offlive 200,signedout "start; wait 61; refresh"      # the list and the file go; the menu is today's signed-out menu
check offline-e-live-401-keeps      offlive 200,401 "start; wait 61; refresh"             # an expired sign-in keeps the list and says so, exactly as today

off_g_reminders() {   # g: after a restart with no network the reminders still come from the saved list
  local h; h=$(off_home)
  off $h $OFF_NOW "$FIXTURES/sample.ics" "$BIN" --menu >/dev/null
  off $h $OFF_NOW $DEAD "$BIN" --reminder-plan --steps "09:40:00; 09:44:00"
}
check offline-g-reminders-from-saved off_g_reminders

# Privacy of the saved list: mode 600, no private address in it (a feed with a secret in its path), gone when signed out of Google
off_privacy() {
  local h feeds port; h=$(off_home); feeds=$(mktemp -d "$SCRATCH/feed.XXXXXX"); mkdir "$feeds/SECRETMARKER-token"; cp "$FIXTURES/sample.ics" "$feeds/SECRETMARKER-token/basic.ics"
  port=$(python3 -I -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])')
  python3 -I -m http.server "$port" --bind 127.0.0.1 -d "$feeds" >/dev/null 2>&1 & local srv=$!
  for _ in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "http://127.0.0.1:$port/" && break; sleep 0.3; done
  local addr="http://127.0.0.1:$port/SECRETMARKER-token/basic.ics"
  off $h $OFF_NOW "$addr" "$BIN" --menu | sed -n '1p'
  kill $srv 2>/dev/null; wait $srv 2>/dev/null || true
  saved_info $h
  echo "lines with the address, its port or its secret: $(grep -ci "secretmarker\|127\.0\.0\.1\|:$port" $h/saved-meetings.json || true)"
  echo "lines with a cookie, key or SAPISID: $(grep -ci 'sapisid\|cookie\|AIza' $h/saved-meetings.json || true)"
  echo "== the same address, server gone (restart offline)"; off $h $OFF_NOW "$addr" "$BIN" --menu | menu_top | sed -n '1p;/Offline/p'
  echo "log mentions the secret: $(grep -ci secretmarker $h/manly-calendar.log 2>/dev/null || true)"
}
check offline-privacy        off_privacy

off_signed_out_file() {   # the file is deleted when Google says signed out
  local h; h=$(off_home)
  env -u NEXTCAL_ICS_FILE NEXTCAL_HOME=$h NEXTCAL_NOW=$OFF_NOW NEXTCAL_FAKE_HTTP_STATUS=200 NEXTCAL_FAKE_HTTP_EVENTS="$FIXTURES/sample.ics" "$BIN" --menu >/dev/null; saved_info $h
  env -u NEXTCAL_ICS_FILE NEXTCAL_HOME=$h NEXTCAL_NOW=$OFF_NOW NEXTCAL_FAKE_HTTP_STATUS=signedout "$BIN" --menu | menu_top | sed -n '1p;/⚠︎\|Sign In/p'; saved_info $h
}
check offline-signed-out-deletes off_signed_out_file
# ---------------------------------------------------------------------------------------------------------------------
# Calendar browsing (docs/spec-calendar-browsing.md): what a click opens, where links go, window states, menu sections.
# Nothing is opened: NEXTCAL_OPEN_LOG records the page instead, and every run uses a scratch settings folder.
BROWSE_HOME="$SCRATCH/browse"; mkdir -p "$BROWSE_HOME"
export NEXTCAL_HOME="$BROWSE_HOME"
BROWSE_ICS="$FIXTURES/browse.ics"
browse() { NEXTCAL_ICS_FILE="$BROWSE_ICS" at "$1" "$BIN" "${@:2}"; }

# Week view of the event's day, with the event selected (eid), in two time zones: the day follows the viewer's zone.
check week-view-hcm         env NEXTCAL_TZ=Asia/Ho_Chi_Minh "$BIN" --week-view-table
check week-view-la          env NEXTCAL_TZ=America/Los_Angeles "$BIN" --week-view-table
# every event page is the Calendar app's week view (https, calendar.google.com), whatever the id
if { NEXTCAL_TZ=Asia/Ho_Chi_Minh "$BIN" --week-view-table; NEXTCAL_TZ=America/Los_Angeles "$BIN" --week-view-table; } | grep -vE '\| https://calendar\.google\.com/calendar/u/0/r/week/20[0-9]{2}/[0-9]{1,2}/[0-9]{1,2}(\?eid=[A-Za-z0-9%_.~-]+)?$' | grep -q .; then
  echo "FAILED   week-view-shape"; fail=1; else echo "ok       week-view-shape"; fi

# Where links go (Google pages in the Calendar app, others in the browser, unsafe or broken ones nowhere) and which links get Join.
check link-routes           "$BIN" --link-routes
# Join for every common call link (one meeting per provider in call-providers.ics): what the button says and the address it opens;
# documents (Docs, Figma, Notion) and other pages on a call provider's host (Slack client, Zoom recording, ...) never get a Join.
CALLS_ICS="$FIXTURES/call-providers.ics"
check join-providers        env NEXTCAL_ICS_FILE="$CALLS_ICS" NEXTCAL_NOW=2026-12-01T06:00:00+07:00 "$BIN" --join-table
join_provider_clicks() { NEXTCAL_ICS_FILE="$CALLS_ICS" NEXTCAL_NOW=2026-12-01T06:00:00+07:00 "$BIN" --click-all | grep '^join '; }
check join-provider-clicks  join_provider_clicks                              # the real Join handler of each menu row
if NEXTCAL_ICS_FILE="$CALLS_ICS" NEXTCAL_NOW=2026-12-01T06:00:00+07:00 "$BIN" --join-table | grep -E '^(Doc review|Figma crit|Notion notes|Slack channel|Zoom recording|GoTo dashboard|BlueJeans pricing|Discord channel|Teams file \(not a call\)|Webex help \(not a call\)|Teams new client chat \(not a call\)|Zoom Docs \(not a call\)):' | grep -qv 'no Join button'; then
  echo "FAILED   documents-never-join"; fail=1; else echo "ok       documents-never-join"; fi
# the click path itself, through the real handler: what would be opened for each address
open_link_clicks() {
  local log="$BROWSE_HOME/open.log"
  for u in "https://docs.google.com/document/d/abc/edit" "https://github.com/org/repo" "http://example.com/plain" "javascript:alert(1)" "JAVASCRIPT:alert(1)" \
           "file:///etc/passwd" "data:text/html,hi" "slack://x" "https:///nohost" "no-scheme.example.com" "https://example.com/$(printf 'a%.0s' $(seq 1 5000))"; do
    rm -f "$log"; NEXTCAL_OPEN_LOG="$log" "$BIN" --open-link "$u"
    printf '%s -> %s\n' "$(printf '%s' "$u" | cut -c1-48)" "$( [ -s "$log" ] && cut -c1-60 "$log" || echo '(nothing opens)')"
  done
}
check open-link-clicks      open_link_clicks
# no unsafe address ever reaches the default browser or the Calendar app
if open_link_clicks | grep -E '^(javascript|JAVASCRIPT|file|data|slack|https:///|no-scheme)' | grep -v 'nothing opens\|-> refused' | grep -q .; then
  echo "FAILED   unsafe-links-never-open"; fail=1; else echo "ok       unsafe-links-never-open"; fi

# What happens for each state of the machine and of the Calendar window; the app is stopped only when it has no window at all.
check open-table            "$BIN" --open-table
# The Dock icon of the running Calendar app (DockIcon.swift): the script that goes into the app, and how it is installed.
# Calendar Desk is the Calendar app: the name of the Calendar app and what each way of opening Calendar Desk does.
check rename-table          "$BIN" --rename-table
check launch-table          "$BIN" --launch-table
check prep-table            "$BIN" --prep-table        # the Calendar window made early (during Install): when each part starts, what Sign In does, its notes
# --check-for-updates is its own reason, and never opens the Calendar window (set up or not)
check launch-check-for-updates bash -c "\"$BIN\" --launch-table | grep -E '^(checkForUpdates, Calendar app (set up|not set up): do not open it|arguments --check-for-updates, login item no: checkForUpdates)\$'"

# The passkey engine (Mozilla's own Firefox, see docs/spec-passkey-engine.md): decisions only, no engine is installed or started.
check dock-hook-bundle-id   "$BIN" --dock-hook-bundle-test            # the boot script follows the bundle id; stops loudly when its line is gone
check engine-table          "$BIN" --engine-table
check engine-pure-table     "$BIN" --engine-pure-table                    # version compare, compatibility.ini, download address, fetch timing, warm path
check engine-switch-table   "$BIN" --engine-switch-table                  # passkeys after an update: menu row, popup note, the one restart question, session tabs
# The owner's Mac on 3 Dec (passkeys after an update): the state file 0.2.1 left after Calendar Desk quit 17 s into
# the download (attempt 18:16:01, marked failed before it began, no engine). 0.2.1 waited a day. Now: 0.2.1's "failed" is tried again
# at once (it cannot tell a quit from a failure), an attempt whose Calendar Desk is gone (process number recorded, nothing runs under
# it) too, and a real failure with no engine waits an hour.
engine_fetch_after_quit() {
  local h; h=$(mktemp -d)
  printf '1796296561.928876\n0.0\n1\n\n' > "$h/engine-fetch.txt"
  for t in 2026-12-03T18:16:41+07:00 2026-12-03T20:30:14+07:00; do echo "== 0.2.1's file, now $t"; NEXTCAL_HOME="$h" NEXTCAL_NOW=$t "$BIN" --engine-fetch-due; done
  printf '1796296561.928876\n0\n0\n\n99999999\n\n' > "$h/engine-fetch.txt"
  echo "== this build's file, cut off (its Calendar Desk is gone), now 18:16:41"; NEXTCAL_HOME="$h" NEXTCAL_NOW=2026-12-03T18:16:41+07:00 "$BIN" --engine-fetch-due
  printf '1796296561.928876\n0\n1\n\n\nno connection to Mozilla\n' > "$h/engine-fetch.txt"
  echo "== this build's file, failed: no connection, now 18:16:41"; NEXTCAL_HOME="$h" NEXTCAL_NOW=2026-12-03T18:16:41+07:00 "$BIN" --engine-fetch-due
  rm -rf "$h"
}
check engine-fetch-after-quit engine_fetch_after_quit
engine_seal_cases() {   # recorded codesign output (shared/tests/fixtures/engine-seal-*.txt)
  for n in pass valid two-only fourth modified missing unsigned other-app; do echo "$n: $("$BIN" --engine-seal-check "$FIXTURES/engine-seal-$n.txt")"; done
}
check engine-seal-check     engine_seal_cases
engine_loader() { NEXTCAL_FIREFOXPWA=/test/bin/firefoxpwa "$BIN" --engine-loader-script SITE123; echo "--- an apostrophe in the path"; NEXTCAL_FIREFOXPWA="/test/it's/firefoxpwa" "$BIN" --engine-loader-script SITE123 | tail -n 1; }
check engine-loader-script  engine_loader
# the three files we add are firefoxpwa's, byte for byte (skipped when firefoxpwa is not installed here)
engine_files_same() {
  local d=/opt/homebrew/opt/firefoxpwa/share/userchrome/runtime
  [ -d "$d" ] || { echo skipped; return; }
  for f in _autoconfig.cfg defaults/pref/autoconfig.js; do
    t=$(mktemp -d); "$BIN" --engine-dump-file "$f" > "$t/x"; cmp -s "$t/x" "$d/$f" && echo "$f: same" || echo "$f: DIFFERS"; rm -rf "$t"
  done
}
if engine_files_same | grep -q DIFFERS; then echo "FAILED   engine-files-same-as-firefoxpwa"; fail=1; else echo "ok       engine-files-same-as-firefoxpwa"; fi
check dock-hook-script      "$BIN" --dock-hook-script
check dock-hook-install     "$BIN" --dock-hook-test
check menu-target           "$BIN" --menu-target-test                  # AppKit really delivers a click to an array target (the design that replaced the crashing js-ctypes callback)
check offline-page          "$BIN" --offline-page-test                 # the page and module put into the Calendar app, shown instead of the engine's error page
# The script inside the Calendar app, run against stand-ins for Firefox (needs node; skipped without it).
if command -v node >/dev/null 2>&1; then
  check hook-menus            node Tests/hook/hook.test.mjs "$BIN"
  if node Tests/hook/offline.test.mjs "$BIN" | tee /tmp/offline-mjs.$$ | grep -q FAILED; then echo "FAILED   offline-module"; grep FAILED /tmp/offline-mjs.$$; fail=1; else echo "ok       offline-module ($(wc -l < /tmp/offline-mjs.$$ | tr -d ' ') checks)"; fi; rm -f /tmp/offline-mjs.$$
else
  echo "skipped  hook-menus (node is not installed)"
fi
if "$BIN" --open-table | grep -E '^running, (window on screen|window minimised|window on another desktop|window closed).*stop the app' | grep -q .; then
  echo "FAILED   never-stop-an-app-with-a-window"; fail=1; else echo "ok       never-stop-an-app-with-a-window"; fi
# a link opens a NEW tab in the running window: the settings that make it so are written, and the launch command carries the page
if setup_dry_run | grep -q 'firefoxpwa.launchType", 1' && setup_dry_run | grep -q 'firefoxpwa.linksTarget", 3' && setup_dry_run | grep -q 'enableTabsMode", true'; then
  echo "ok       new-tab-settings"; else echo "FAILED   new-tab-settings"; fail=1; fi

# Clicks on every row, Join button, link and footer item of a menu, through the real handlers.
check click-all-sample      env NEXTCAL_NOW=2026-12-01T09:00:00+07:00 "$BIN" --click-all
check click-all-browse      browse 2026-12-01T08:00:00+07:00 --click-all
# a row click always opens the Calendar app's week view, never the default browser
if browse 2026-12-01T08:00:00+07:00 --click-all | grep '^row ' | grep -vq -- '-> calendar-app https://calendar.google.com/calendar/u/0/r/week/'; then
  echo "FAILED   row-click-opens-calendar-app"; fail=1; else echo "ok       row-click-opens-calendar-app"; fi
# Join: Google Meet in the Calendar app, every other provider in the default browser
if browse 2026-12-01T08:00:00+07:00 --click-all | grep '^join ' | grep -E 'teams|webex|whereby|zoom' | grep -q 'calendar-app'; then
  echo "FAILED   join-non-google-in-browser"; fail=1; else echo "ok       join-non-google-in-browser"; fi
if browse 2026-12-01T08:00:00+07:00 --click-all | grep 'meet.google.com' | grep -vq 'calendar-app'; then
  echo "FAILED   join-meet-in-calendar-app"; fail=1; else echo "ok       join-meet-in-calendar-app"; fi

# Menu browsing: sections, running meeting that began before midnight, all-day (several days), long and non-ASCII titles, empty calendar.
check menu-browse-0800      browse 2026-12-01T08:00:00+07:00 --menu
check menu-browse-after-midnight browse 2026-12-02T00:10:00+07:00 --menu      # the 23:00 meeting is still running: listed under Today with ▸
check menu-empty            env NEXTCAL_ICS_FILE="$FIXTURES/empty.ics" NEXTCAL_NOW=2026-12-01T08:00:00+07:00 "$BIN" --menu
# upcoming only: at each fake time, today's section of the sample calendar (a meeting is hidden from the minute it ends)
sections_by_time() {
  for t in 00:00 09:44 09:45 10:14 10:15 10:30 14:59 15:00 16:59 17:00 23:59; do
    echo "== $t"; at "2026-12-01T$t:00+07:00" "$BIN" --menu | sed -n '1,/^  ------/p' | grep -v -e '^ICON' -e '^  ------'
  done
}
check menu-sections-by-time sections_by_time
# a finished meeting never shows: at 10:30 sharp the 10:15-10:30 meeting is gone
if at 2026-12-01T10:30:00+07:00 "$BIN" --menu | grep -q 'Team standup'; then echo "FAILED   menu-hides-finished"; fail=1; else echo "ok       menu-hides-finished"; fi
# no more meetings today: the line and the idle icon appear exactly when nothing timed is left
if at 2026-12-01T16:59:00+07:00 "$BIN" --menu | grep -q 'No more meetings today' ; then echo "FAILED   no-more-line-too-early"; fail=1; else echo "ok       no-more-line-too-early"; fi
if at 2026-12-01T17:00:00+07:00 "$BIN" --menu | grep -q 'No more meetings today' ; then echo "ok       no-more-line-when-done"; else echo "FAILED   no-more-line-when-done"; fail=1; fi

# 50 events: every event is listed (no cap), each click works, the menu text stays one line per event
many_events() {
  local f="$BROWSE_HOME/many.ics"
  { echo "BEGIN:VCALENDAR"; echo "VERSION:2.0"
    for n in $(seq 1 50); do
      if [ "$n" -le 30 ]; then d=20261201; m=$(( (n - 1) * 5 + 540 )); else d=20261202; m=$(( (n - 31) * 5 + 540 )); fi
      printf 'BEGIN:VEVENT\nUID:many%s@test\nDTSTART;TZID=Asia/Ho_Chi_Minh:%sT%02d%02d00\nDTEND;TZID=Asia/Ho_Chi_Minh:%sT%02d%02d00\nSUMMARY:Event %02d\n' "$n" "$d" $((m / 60)) $((m % 60)) "$d" $(((m + 5) / 60)) $(((m + 5) % 60)) "$n"
      [ $((n % 3)) = 0 ] && printf 'DESCRIPTION:https://zoom.us/j/%s\n' "$n"
      echo "END:VEVENT"
    done; echo "END:VCALENDAR"; } > "$f"
  local out; out=$(NEXTCAL_ICS_FILE="$f" at 2026-12-01T08:00:00+07:00 "$BIN" --menu)
  echo "$out" | sed -n 1p
  echo "rows under Today: $(echo "$out" | sed -n '/^  Today/,/^  Tomorrow/p' | grep -c -E '^  [0-9]{2}:[0-9]{2}')"
  echo "rows under Tomorrow: $(echo "$out" | sed -n '/^  Tomorrow/,$p' | grep -c -E '^  [0-9]{2}:[0-9]{2}')"
  echo "Join buttons: $(echo "$out" | grep -c 'Join button')"
  echo "first: $(echo "$out" | grep -m1 'Event 01')"
  echo "last of today: $(echo "$out" | grep 'Event 30')"
  echo "last of tomorrow: $(echo "$out" | grep 'Event 50')"
  echo "clicks that open something: $(NEXTCAL_ICS_FILE="$f" at 2026-12-01T08:00:00+07:00 "$BIN" --click-all | grep -c -- '-> calendar-app\|-> https')"
}
check menu-50-events        many_events

# One-time copy from the early NextCal settings folder: copied once, never overwrites, old folder untouched, second run does nothing,
# never looked at when NEXTCAL_HOME is set, only an allow-list of files is copied. Scratch folders only; the real ~/.config is never read.
migration() {
  local S; S=$(mktemp -d)
  mkdir -p "$S/old/sub" "$S/new"
  echo "https://example.invalid/a.ics" > "$S/old/ics-url.txt"; echo deep > "$S/old/sub/b.txt"; echo old-flag > "$S/old/first-run-done"
  echo "ics: https://secret.invalid/private-token/basic.ics" > "$S/old/nextcal.log"; echo "#!/bin/bash" > "$S/old/NextCal-install.command"; touch "$S/old/NextCal-install.running" "$S/old/live-guard.json"
  echo "mine" > "$S/new/first-run-done"
  local before; before=$(cd "$S/old" && find . -type f | sort | xargs shasum | shasum)
  echo "1st run:  $("$BIN" --migrate-test "$S/old" "$S/new")"
  echo "marker file mode: $(stat -f %Lp "$S/new/.migrated-from-nextcal")"
  echo "existing file kept: $(cat "$S/new/first-run-done")"
  echo "copied file: $(cat "$S/new/ics-url.txt")"
  echo "not copied (log, install files, pause, subfolders): $(cd "$S/new" && ls -A | tr '\n' ' ')"
  echo "old folder unchanged: $([ "$before" = "$(cd "$S/old" && find . -type f | sort | xargs shasum | shasum)" ] && echo yes || echo NO)"
  rm "$S/new/ics-url.txt"; echo later > "$S/old/later.txt"
  echo "2nd run:  $("$BIN" --migrate-test "$S/old" "$S/new")"
  echo "deleted file stays deleted: $([ -e "$S/new/ics-url.txt" ] && echo NO || echo yes); new old-file not copied: $([ -e "$S/new/later.txt" ] && echo NO || echo yes)"
  # through the app's own settings folder: HOME is a scratch home with an early NextCal folder
  mkdir -p "$S/home/.config/nextcal"; echo "https://example.invalid/b.ics" > "$S/home/.config/nextcal/ics-url.txt"
  echo "config dir: $(env -u NEXTCAL_HOME HOME="$S/home" "$BIN" --config-dir --launch | sed "s#$S#<scratch>#")"
  echo "copied into manly-calendar: $(cat "$S/home/.config/manly-calendar/ics-url.txt")"
  echo "old config folder still there: $(cat "$S/home/.config/nextcal/ics-url.txt"), files $(ls -A "$S/home/.config/nextcal" | wc -l | tr -d ' ')"
  rm "$S/home/.config/manly-calendar/ics-url.txt"; env -u NEXTCAL_HOME HOME="$S/home" "$BIN" --config-dir --launch >/dev/null
  echo "second launch copies nothing: $([ -e "$S/home/.config/manly-calendar/ics-url.txt" ] && echo NO || echo yes)"
  # a scratch NEXTCAL_HOME: the old folder is never read
  mkdir -p "$S/home2/.config/nextcal"; echo x > "$S/home2/.config/nextcal/ics-url.txt"
  NEXTCAL_HOME="$S/scratch" HOME="$S/home2" "$BIN" --config-dir --launch >/dev/null
  echo "NEXTCAL_HOME set: nothing copied: $([ -e "$S/scratch/ics-url.txt" ] || [ -e "$S/home2/.config/manly-calendar" ] && echo NO || echo yes)"
  echo "command-line modes (no --launch) never copy: $(mkdir -p "$S/home3/.config/nextcal"; echo x > "$S/home3/.config/nextcal/ics-url.txt"; env -u NEXTCAL_HOME HOME="$S/home3" "$BIN" --config-dir >/dev/null; [ -e "$S/home3/.config/manly-calendar" ] && echo NO || echo yes)"
  rm -rf "$S"
}
check migration-from-nextcal migration

# Test isolation: command-line modes with NEXTCAL_HOME unset and an empty HOME that holds an early NextCal folder.
# Nothing may be created or copied under that HOME; the listing shows only what was planted.
home_untouched() {
  local h="$SCRATCH/emptyhome"; rm -rf "$h"; mkdir -p "$h/.config/nextcal"; echo "https://example.invalid/a.ics" > "$h/.config/nextcal/ics-url.txt"
  for mode in --dump --menu --brand-links --config-dir --gate-table --window-table --link-routes --open-table --status-lines \
              --first-run-text --settings-text --welcome-transitions --week-view-table --click-all --print-install-script --clipping; do
    env -u NEXTCAL_HOME HOME="$h" NEXTCAL_NOW=2026-12-01T09:00:00+07:00 NEXTCAL_FAKE_DEPS=ready "$BIN" $mode >/dev/null 2>&1 || true
  done
  (cd "$h" && find . -mindepth 1 | sort)
}
check home-untouched        home_untouched

# Launch gate (REQ-BROWSE-22/23): the decisions at fixed times, and the real gate and file lock with ten processes at once (a pretend app).
check launch-gate-table     "$BIN" --gate-table
gate_storm() {
  local t; t=$(mktemp -d); local B="$PWD/$BIN"
  count() { grep -c "^$1" "$t/sim-events.log" 2>/dev/null || true; }
  # A request that starts late (the machine is busy) may find the app already running and only asks for its window: that is not a
  # second start either, so "dropped" and "only brought to the front" are counted together.
  quiet() { echo $(( $(count dropped) + $(count front) )); }
  echo "== cold start, ten requests with no page at once"
  for i in $(seq 10); do NEXTCAL_HOME="$t" "$B" --gate-sim - & done; wait
  echo "app starts: $(count launch); tabs: $(count tab); dropped or only brought to the front: $(quiet)"
  rm -rf "$t"; t=$(mktemp -d)
  echo "== cold start, ten requests with the same page at once"
  for i in $(seq 10); do NEXTCAL_HOME="$t" "$B" --gate-sim https://x.example/a & done; wait
  echo "app starts: $(count launch); tabs: $(count tab); dropped or only brought to the front: $(quiet)"
  rm -rf "$t"; t=$(mktemp -d)
  echo "== cold start, three different pages at once: one start, then the latest waiting page opens once"
  for u in a b c; do NEXTCAL_HOME="$t" "$B" --gate-sim https://x.example/$u & done; wait
  echo "app starts: $(count launch); tabs: $(count tab); dropped or only brought to the front: $(quiet)"
  sleep 0.3
  echo "== app running: the same page five times quickly, then another page"
  for i in 1 2 3 4 5; do NEXTCAL_HOME="$t" "$B" --gate-sim https://x.example/same; done
  NEXTCAL_HOME="$t" "$B" --gate-sim https://x.example/other
  echo "tabs of 'same': $(grep -c 'tab https://x.example/same' "$t/sim-events.log"); tabs of 'other': $(grep -c 'tab https://x.example/other' "$t/sim-events.log"); app starts: $(count launch)"
  rm -rf "$t"
}
check launch-gate-storm     gate_storm

check welcome-transitions   "$BIN" --welcome-transitions   # the failed-install line appears exactly when the script ended and a tool is still missing

# Command Line Tools dialog (opens behind Terminal): the script says what to do if it is not visible and brings Apple's dialog forward
clt_dialog_lines() {
  NEXTCAL_HOME=/nonexistent-manly-calendar-test/home NEXTCAL_FAKE_DEPS=missing:clt,brew,firefoxpwa,runtime "$BIN" --print-install-script | grep -E 'Not visible|installondemand'
}
check install-script-clt-dialog clt_dialog_lines


# Privacy: the launch gate keeps no page address on disk: only a hash, mode 600, entries pruned, file deleted when nothing is left.
gate_file_privacy() {
  local t="$SCRATCH/gatefile"; rm -rf "$t"; mkdir -p "$t"; local f="$t/calendar-gate.json"
  NEXTCAL_HOME="$t" "$BIN" --gate-sim "https://calendar.google.com/calendar/u/0/r/week/2026/12/1?eid=SECRETEID123"
  echo "file after a request with a page: $([ -f "$f" ] && echo present || echo absent), mode $(stat -f %Lp "$f" 2>/dev/null)"
  echo "contains the address, the host or the eid: $(grep -ciE 'SECRETEID|calendar\.google|https?:' "$f" || true)"
  echo "keys are 64-character hashes: $(grep -oE '"[0-9a-f]{64}"' "$f" | wc -l | tr -d ' ')"
  sleep 5.2
  NEXTCAL_HOME="$t" "$BIN" --gate-sim -
  echo "file after 5 s and a request with no page: $([ -f "$f" ] && echo present || echo absent)"
}
check gate-file-privacy     gate_file_privacy

# The gate file does not wait for the next request: launch and quit delete it (cleanup), unless a page is still waiting for the app.
gate_file_cleanup() {
  local t="$SCRATCH/gatecleanup"; rm -rf "$t"; mkdir -p "$t"; local f="$t/calendar-gate.json"
  NEXTCAL_HOME="$t" "$BIN" --gate-sim "https://x.example/page"
  echo "after a request: $([ -f "$f" ] && echo present || echo absent)"
  NEXTCAL_HOME="$t" "$BIN" --gate-cleanup
  echo "after quit (cleanup): $([ -f "$f" ] && echo present || echo absent)"
  NEXTCAL_HOME="$t" "$BIN" --gate-sim "https://x.example/page"
  NEXTCAL_HOME="$t" "$BIN" --config-dir --launch >/dev/null
  echo "after launch: $([ -f "$f" ] && echo present || echo absent)"
  rm -rf "$t"; NEXTCAL_HOME="$t" "$BIN" --gate-cleanup
  echo "cleanup with no settings folder creates nothing: $([ -e "$t" ] && echo NO || echo yes)"
}
check gate-file-cleanup     gate_file_cleanup

# The launch path: the one-time copy runs right before the app starts. A grep is enough: the command-line modes exit earlier.
launch_call() {   # 1 when Config.prepareForLaunch() is called within the 3 lines before app.run()
  grep -B3 -x 'app.run()' Sources/CalendarDesk/main.swift | grep -c '^Config.prepareForLaunch()' || true
}
check launch-path-call      launch_call
# quit-cleanup-call (the gate file is deleted at quit, and both parts quit) lives in Tests/checks/t10.sh

# One file per fix task in Tests/checks/: each only calls `check` (loaded here so tasks never edit this file at the same time).
for f in Tests/checks/*.sh; do [ -f "$f" ] && . "$f"; done

# --- Calendars and accounts (spec-reminders-accounts) ---
# Fake accounts: NEXTCAL_ICS_FILES="path|Calendar|address|#rrggbb[|calendar id];..." (REQ-ACC-12), a fake clock, a scratch settings folder each.
FX="$FIXTURES"
ACC_A="$FX/account-a.ics|Work|work@example.com|#4285f4"
ACC_B="$FX/account-b.ics|Personal|me@example.com|#0b8043"
ACC_HOL="$FX/holidays-vn.ics|Holidays in Vietnam|me@example.com|#33b679|en.vietnamese#holiday@group.v.calendar.google.com"
ACC_BDAY="$FX/birthdays.ics|Birthdays|me@example.com|#8e24aa|addressbook#contacts@group.v.calendar.google.com"
ACC_C="$FX/account-c.ics|Family|me@example.org|#f4511e"
acc() {   # files, then the command: a fresh settings folder unless ACC_HOME is set
  local files=$1; shift
  local h=${ACC_HOME:-$(mktemp -d "$SCRATCH/acc.XXXXXX")}
  NEXTCAL_HOME="$h" NEXTCAL_ICS_FILES="$files" NEXTCAL_NOW=${ACC_NOW:-2026-12-01T09:00:00+07:00} "$@"
}
check acc-01-merged-list      acc "$ACC_A;$ACC_B;$ACC_HOL" "$BIN" --menu       # two accounts: colour dot and short name in each row; declined hidden; focus time and out of office listed
check acc-01-merged-dump      acc "$ACC_A;$ACC_B;$ACC_HOL" "$BIN" --dump       # calendar, account, answer and event type of each meeting
acc_settings_text() { acc "$ACC_A;$ACC_B;$ACC_HOL" env NEXTCAL_NO_LOGIN_ITEM=1 "$BIN" --settings-text || true; }
check acc-01-settings-text    acc_settings_text                                # the section's own text, 25-word budget without names and addresses
if acc_settings_text | grep -qE "OVER BUDGET|PATH IN TEXT"; then echo "FAILED   acc-01-settings-budget"; fail=1; else echo "ok       acc-01-settings-budget"; fi
acc_clipping() { acc "$ACC_A;$ACC_B;$ACC_HOL" env NEXTCAL_NO_LOGIN_ITEM=1 NEXTCAL_FAKE_DEPS=ready "$BIN" --clipping | grep -c CLIPPED || true; }
check acc-01-settings-not-clipped acc_clipping
acc_off() {   # REQ-ACC-05: an unticked calendar is not read; Settings order and ticks live in calendars.json
  local h; h=$(mktemp -d "$SCRATCH/acc.XXXXXX")
  ACC_HOME=$h acc "$ACC_A;$ACC_B" "$BIN" --calendars-sim "untick Personal; tick Personal"
  echo "-- Personal unticked in calendars.json, then a new start reads only Work:"
  ACC_HOME=$h acc "$ACC_A;$ACC_B" "$BIN" --calendars-sim "untick Personal" >/dev/null
  ACC_HOME=$h acc "$ACC_A;$ACC_B" "$BIN" --dump
}
check acc-02-untick           acc_off                                        # meetings leave at once from the loaded data; a tick asks a read (reads asked: 1)
acc_first_seen() {
  local h; h=$(mktemp -d "$SCRATCH/acc.XXXXXX")
  echo "-- first time: holidays and birthdays off, the rest on"
  ACC_HOME=$h acc "$ACC_A;$ACC_B;$ACC_HOL;$ACC_BDAY" "$BIN" --calendar-choices
  echo "-- the person ticks the holidays; a later read does not undo it"
  ACC_HOME=$h acc "$ACC_A;$ACC_B;$ACC_HOL;$ACC_BDAY" "$BIN" --calendars-sim "tick Holidays in Vietnam" >/dev/null
  ACC_HOME=$h acc "$ACC_A;$ACC_B;$ACC_HOL;$ACC_BDAY" "$BIN" --calendar-choices
}
check acc-03-first-seen-ticks acc_first_seen
check acc-04-same-meeting-once acc "$ACC_B;$ACC_A" "$BIN" --dump              # "Shared planning" is on both accounts: once
acc_discovery() {
  for answers in "200:a@example.com,200:b@example.org,401" "200:a@example.com,200:b@example.org,200:B@EXAMPLE.org,200:c@example.net" "200:a@example.com,401" "200:a@example.com,403" \
                 "200:a@example.com,200:b@example.org,200:c@example.net,200:d@example.com,200:e@example.com,200:f@example.com,200:g@example.com" "200"; do
    echo "== $answers"; NEXTCAL_FAKE_ACCOUNTS="$answers" "$BIN" --accounts-discover
  done
}
check acc-05-discovery        acc_discovery                                   # no network: fake answers; stops at the first 401/403 or a repeated address; at most six
acc_links() { acc "$ACC_A;$ACC_B" "$BIN" --click-all; }
check acc-06-links-by-address acc_links                                       # event page and Meet join carry authuser=<address>
if acc_links | grep -q "/u/[0-9]"; then echo "FAILED   acc-06-no-index-in-links"; fail=1; else echo "ok       acc-06-no-index-in-links"; fi
acc_one_account() {   # REQ-ACC-07: with one account the menu is the one of today (only the "Updated" line names the source)
  local a b
  a=$(NEXTCAL_NOW=2026-12-01T09:00:00+07:00 NEXTCAL_HOME="$SCRATCH/acc-one" NEXTCAL_ICS_FILES="$FX/sample.ics|Calendar|me@example.com|#4285f4" "$BIN" --menu | grep -v '^  Updated')
  b=$(NEXTCAL_NOW=2026-12-01T09:00:00+07:00 "$BIN" --menu | grep -v '^  Updated')
  [ "$a" = "$b" ] && echo "one account: same menu as without accounts" || { echo "one account: DIFFERENT"; diff <(echo "$a") <(echo "$b") | head; }
  NEXTCAL_NOW=2026-12-01T09:00:00+07:00 NEXTCAL_HOME="$SCRATCH/acc-one" NEXTCAL_ICS_FILES="$FX/sample.ics|Calendar|me@example.com|#4285f4" "$BIN" --click-all | diff - <(NEXTCAL_NOW=2026-12-01T09:00:00+07:00 "$BIN" --click-all) >/dev/null \
    && echo "one account: same links as without accounts" || echo "one account: links DIFFER"
}
check acc-07-one-account-unchanged acc_one_account
check acc-08-accepted-account acc "$ACC_A;$ACC_B" "$BIN" --dump              # accepted on B, not answered on A: shown as B (see its join in acc-06)
acc_tie() {   # same meeting, nobody accepted: the organizer's account, then Settings order
  local t="$SCRATCH/acc-tie"; mkdir -p "$t"
  sed 's/ATTENDEE;PARTSTAT=ACCEPTED:mailto:me@example.com/ATTENDEE;PARTSTAT=NEEDS-ACTION:mailto:me@example.com/' "$FX/account-b.ics" > "$t/b.ics"
  echo "-- both not answered, Settings order A, B:"; acc "$ACC_A;$t/b.ics|Personal|me@example.com|#0b8043" "$BIN" --dump | grep "Shared planning"
  echo "-- both not answered, Settings order B, A:"; acc "$t/b.ics|Personal|me@example.com|#0b8043;$ACC_A" "$BIN" --dump | grep "Shared planning"
  sed 's/ORGANIZER:mailto:boss@example.com/ORGANIZER:mailto:me@example.com/' "$t/b.ics" > "$t/c.ics"
  echo "-- both not answered, B is the organizer, Settings order A, B:"; acc "$ACC_A;$t/c.ics|Personal|me@example.com|#0b8043" "$BIN" --dump | grep "Shared planning"
  sed 's/PARTSTAT=ACCEPTED:mailto:me@example.com/PARTSTAT=DECLINED:mailto:me@example.com/' "$FX/account-b.ics" > "$t/d.ics"
  echo "-- declined on B, not answered on A:"; acc "$ACC_A;$t/d.ics|Personal|me@example.com|#0b8043" "$BIN" --dump | grep "Shared planning"
}
check acc-08-account-choice-ties acc_tie
acc_signed_out() {   # REQ-ACC-11: an account that is gone leaves the menu; its ticks stay for 30 days
  local h; h=$(mktemp -d "$SCRATCH/acc.XXXXXX")
  cat > "$h/calendars.json" <<'JSON'
{"version":1,"accounts":{
 "gone@example.net":{"lastSeen":1795917600,"calendars":{"Old":true,"Other":false}},
 "ancient@example.net":{"lastSeen":1792634400,"calendars":{"Old":true}}}}
JSON
  ACC_HOME=$h acc "$ACC_A" "$BIN" --menu | grep -E "^  [●0-9▸]"
  ACC_HOME=$h acc "$ACC_A" "$BIN" --calendar-choices
  echo "calendars.json keeps gone@example.net: $(grep -c 'gone@example.net' "$h/calendars.json"); drops ancient@example.net (40 days): $(grep -c 'ancient@example.net' "$h/calendars.json")"
}
check acc-09-signed-out-keeps-ticks acc_signed_out
check acc-10-add-account-route "$BIN" --add-account-route                    # AddSession page in the Calendar window, nothing else
check acc-11-same-short-name  acc "$ACC_B;$ACC_C" "$BIN" --menu              # me@example.com and me@example.org: full addresses in the rows
# f (needs the fake accounts above): the saved file follows the accounts of the last read, and the tick choices
off_f_accounts() {   # f: the file holds the accounts of the last read; one that is gone drops out
  local h; h=$(off_home)
  keys() { grep -E '^    "[^"]*" : \[' $h/saved-meetings.json | tr -s " "; }
  echo "== two accounts"; ACC_HOME=$h acc "$ACC_A;$ACC_B" "$BIN" --menu >/dev/null; keys
  echo "== only one left"; ACC_HOME=$h acc "$ACC_A" "$BIN" --menu >/dev/null; keys
  saved_info $h
}
check offline-f-accounts-drop-out off_f_accounts
off_f_untick() {   # f: a calendar unticked later still hides its meetings from the saved list at the next start
  local h; h=$(off_home)
  ACC_HOME=$h acc "$ACC_A;$ACC_B" "$BIN" --menu | grep -E "^  [●0-9▸]" | sed 's/^/before: /'
  ACC_HOME=$h acc "$ACC_A;$ACC_B" "$BIN" --calendars-sim "untick Personal" >/dev/null
  ACC_HOME=$h acc "" env NEXTCAL_ICS_FILE=$DEAD "$BIN" --menu | grep -E "^  [●0-9▸]|Offline" | sed 's/^/after, offline: /'
}
check offline-f-untick-hides   off_f_untick
off_f_restart_dots() {   # f: two accounts, then a restart with no network: the rows keep the account dots and the short labels of the online menu
  local h; h=$(off_home)
  ACC_HOME=$h acc "$ACC_A;$ACC_C" "$BIN" --menu | grep -E "^  [●0-9▸]" | sed 's/^/online:  /'
  ACC_HOME=$h acc "" env NEXTCAL_ICS_FILE=$DEAD "$BIN" --menu | grep -E "^  [●0-9▸]|Offline" | sed 's/^/offline: /'
  echo "saved file keeps the account order: $(grep -A3 '"order"' $h/saved-meetings.json | tr -d ' \n')"
}
check offline-f-restart-keeps-dots off_f_restart_dots
off_no_provider() {   # live updates off and no address: nothing to show, so the list and the file go (the same as Windows and Linux)
  local h; h=$(off_home)
  off $h $OFF_NOW "$FIXTURES/sample.ics" "$BIN" --menu >/dev/null; saved_info $h
  printf 'off\n' > $h/live-updates
  env -u NEXTCAL_ICS_FILE NEXTCAL_HOME=$h NEXTCAL_NOW=$OFF_NOW "$BIN" --menu | menu_top | sed -n '1p;/⚠︎\|Live updates/p'; saved_info $h
}
check offline-no-provider-clears off_no_provider
check offline-rules            "$BIN" --offline-rules-test               # retry schedule 30 then 55 s, one read at a time, network codes, seeding

# REQ-ACC-06: Calendar Desk never writes to Google. No request in the code uses a method other than GET.
acc_no_writes() {
  grep -nE 'httpMethod *= *"(POST|PUT|PATCH|DELETE)"|"(POST|PUT|PATCH|DELETE)" *,? *forHTTPHeaderField|httpBody|uploadTask|\.upload\(' Sources/CalendarDesk/*.swift | grep -v -e "^Sources/CalendarDesk/ReminderPreview" -e "^Sources/CalendarDesk/ReportWindow.swift" || true   # ReportWindow.swift: the one POST, a problem report to Calendar Desk's own report service when the person presses Send Report
  echo "writes to Google found above: none expected"
}
check acc-06-no-google-writes acc_no_writes
# live discovery degrades safely: the pure rule on the fake answers of the real code path (index 1 not 200 = one account, as today)
acc_degrade() { NEXTCAL_FAKE_ACCOUNTS="200:me@example.com,429" "$BIN" --accounts-discover; NEXTCAL_FAKE_ACCOUNTS="200:me@example.com,0" "$BIN" --accounts-discover; }
check acc-05-live-degrades-to-one acc_degrade
# --- Reminders (spec-reminders-accounts) ---
# `--reminder-plan` runs the reminder rules with a fake clock and prints what the notice, the menu bar and the full-screen card show at
# each step (step language: Sources/CalendarDesk/ReminderPlanMode.swift). Each run has its own scratch settings folder.
rem() {   # rem <fixture in shared/tests/fixtures> "<steps>" [extra option]
  local h; h=$(mktemp -d "$SCRATCH/rem.XXXXXX")
  NEXTCAL_HOME=$h NEXTCAL_ICS_FILE="$FIXTURES/$1" NEXTCAL_NOW="${REM_NOW:-2026-12-01T09:00:00+07:00}" "$BIN" --reminder-plan --steps "$2" ${3:+"$3"}
  rm -rf "$h"
}
SOLO=reminders-solo.ics ALL=reminders.ics
# the notice rows of a run: "HH:MM:SS notice-line"
rem_first_notice() {   # the first moment of 09:45 to 10:00 at which a notice shows, per lead time (CASE-REM-02)
  for lead in off 0 1 2 5 10; do
    local first; first=$(rem $SOLO "settings cover=off lead=$lead; 09:45:00..10:00:00/30s" | awk '/^[0-9][0-9]:/ { t=$1 } /^    notice: [^-]/ { print t; exit }')
    echo "lead=$lead: first notice at ${first:-never}"
  done
}
rem_text() {   # CASE-REM-03: with a call link and without
  rem $ALL "09:58:00; 10:28:00"
}
rem_two_at_once() {   # CASE-REM-05: two at 10:00, sorted, a pill each, Dismiss All; Join row 1 leaves row 2
  rem $ALL "09:58:00; notice join 1; 09:59:00; notice dismiss-all; 10:00:00"
}
rem_routes() {   # CASE-REM-06: Meet goes to the Calendar app, Zoom to the browser, Open Event to the event page; each counts as acted on
  rem $ALL "09:58:00; notice join 1; notice join 1; 10:28:00; notice open 1; 10:28:30"
}
rem_dismiss() {   # CASE-REM-07: Dismiss ends every reminder for that meeting, also after a relaunch
  rem $SOLO "settings cover=on; 09:58:00; notice dismiss 1; 09:59:00; 10:00:00; relaunch; 10:00:30; 10:01:00"
}
rem_never() {   # CASE-REM-08: cancelled, declined, focus time and all-day never remind (lead 10 so the notice would be early)
  rem $ALL "settings lead=10 cover=on; 10:49:00; 10:50:00; 10:58:00; 10:59:00; 11:00:00; 11:20:00; 11:29:00; 11:30:00; 11:50:00; 11:59:00; 12:00:00; 12:01:00"
}
rem_moved() {   # CASE-REM-09: moved between two reads: the old mark goes, the new one is added; a moved instance of a weekly meeting
  rem $SOLO "settings cover=off; 09:58:00; reload reminders-solo-moved.ics; 09:58:30; 10:00:00; 10:17:00; 10:18:00; 10:19:00; 10:20:00"
  echo "== a moved instance of a weekly meeting (13:00 became 14:30)"
  rem $ALL "settings cover=off lead=2; 12:58:00; 13:00:00; 14:27:00; 14:28:00"
}
rem_bar_no_notice() {   # CASE-REM-10: glow at 09:59:00 and red "now" at 10:00:00 with the notice Off
  rem $SOLO "settings cover=off lead=off; 09:58:59; 09:59:00; 09:59:59; 10:00:00; 10:00:59; 10:01:00"
}
rem_click() {   # CASE-REM-11: a click stops the signal for good
  echo "== click at minute 1: no red at minute 0"; rem $SOLO "settings cover=off; 09:59:00; click-bar@09:59:10; 10:00:00; 10:01:00"
  echo "== click at minute 0"; rem $SOLO "settings cover=off; 10:00:00; click-bar@10:00:30; 10:01:00"
  echo "== no click: breathes 60 s, steady, stops at +5 min"; rem $SOLO "settings cover=off lead=off; 10:00:00; 10:00:59; 10:01:00; 10:04:59; 10:05:00"
  echo "== a click does not close the notice"; rem $SOLO "settings cover=off; 09:59:00; click-bar@09:59:10"
  echo "== animate off: no signal"; rem $SOLO "settings cover=off animate=off; 09:59:00; 10:00:00"
}
rem_full_keys() {   # CASE-REM-12: full-screen at 10:00 only, closes the notice; keys; 0.6 s guard; two at once = one card with two Joins
  echo "== one meeting"; rem $SOLO "settings cover=on; 09:58:00; 09:59:59; 10:00:00; key return@0.3; key esc@0.5; key return@0.7"
  echo "== two at once: 2 is the second Join, the first meeting falls back to the notice"; rem $ALL "settings cover=on; 10:00:00; key 3@0.9; key 2@0.9; 10:00:01"
  echo "== Join on the card button"; rem $ALL "settings cover=on; 10:00:00; full join 1; 10:00:01; notice dismiss 1; 10:00:02"
  echo "== Esc is Dismiss All"; rem $ALL "settings cover=on; 10:00:00; key esc@0.9; 10:00:01; 10:01:00"
  echo "== no call link: Open Event"; rem $ALL "settings cover=on; 10:30:00; key return@0.9"
  echo "== more than three: three on the card, the rest in the notice"; rem reminders-many.ics "settings cover=on; 13:58:00; 14:00:00; key esc@0.9; 14:00:01"
}
rem_snooze() {   # CASE-REM-13: Snooze once, 60 s later, without Snooze
  rem $SOLO "settings cover=on; 10:00:00; key s@0.9; 10:00:30; 10:01:00; key s@0.9; key esc@1.0; 10:01:30"
}
rem_settings() {   # CASE-REM-14: a change applies to the next mark at once, survives a relaunch; a damaged file means defaults
  local h; h=$(mktemp -d "$SCRATCH/rem.XXXXXX")
  NEXTCAL_HOME=$h NEXTCAL_ICS_FILE="$FIXTURES/$SOLO" NEXTCAL_NOW=2026-12-01T09:00:00+07:00 "$BIN" --reminder-plan --steps "09:55:00; settings lead=5; 09:55:01; settings lead=5 animate=off cover=on mic=off sound=Tink; relaunch; settings-file damaged; relaunch; settings lead=1; settings-file delete"
  echo "== reminders.json after the last change"; cat "$h/reminders.json" 2>/dev/null || echo "(no file)"
  NEXTCAL_HOME=$h NEXTCAL_ICS_FILE="$FIXTURES/$SOLO" NEXTCAL_NOW=2026-12-01T09:00:00+07:00 "$BIN" --reminder-plan --steps "settings lead=10 cover=on" >/dev/null
  echo "== the file"; cat "$h/reminders.json"
  echo '{"remindMinutes": 7, "sound": "Bell", "coverScreen": "yes", "animateMenuBar": false}' > "$h/reminders.json"
  echo "== nonsense values keep the default, good ones stay"; NEXTCAL_HOME=$h NEXTCAL_ICS_FILE="$FIXTURES/$SOLO" NEXTCAL_NOW=2026-12-01T09:00:00+07:00 "$BIN" --reminder-plan --steps "" | head -1
  rm -rf "$h"
}
rem_sleep() {   # CASE-REM-15 and 16: a clock jump (sleep) shows one notice, no full screen after 2 minutes; a whole meeting slept through shows nothing
  echo "== 09:50 to 10:03"; rem $SOLO "settings cover=on; 09:50:00; 10:03:00"
  echo "== 09:50 to 10:01: the card still shows (under 2 minutes)"; rem $SOLO "settings cover=on; 09:50:00; 10:01:00"
  echo "== 09:50 to 10:45 and 11:05: every meeting over or started over 10 minutes ago"; rem $ALL "09:50:00; 10:45:00; 11:05:00"
  echo "== 09:50 to 10:15: started over 10 minutes ago, not over: no notice (past the 10 minutes)"; rem $SOLO "09:50:00; 10:15:00"
}
rem_sound() {   # CASE-REM-21: played once with the notice, never on a countdown update, none by default
  echo "== Glass"; rem $SOLO "settings cover=off sound=Glass; 09:57:00; 09:58:00; 09:59:00; 10:00:00; 10:01:00"
  echo "== default"; rem $SOLO "09:58:00"
  echo "== a meeting added by a later read joins the open notice: its own sound"; rem $SOLO "settings cover=off sound=Ping lead=5; 09:55:00; reload reminders.ics; 09:56:00; 09:57:00"
}
rem_back_to_back() {   # CASE-REM-22: the 10:30 meeting is reminded at 10:28 while the 10:00 one runs
  rem $ALL "settings cover=off lead=2; 10:27:00; 10:28:00; 10:29:00; 10:30:00"
}
rem_full_rules() {   # CASE-REM-23
  echo "== closes by itself 10 minutes after the start"; rem $SOLO "settings cover=on; 10:00:00; 10:09:59; 10:10:00"
  echo "== microphone in use at 10:00: the notice instead"; rem $SOLO "settings cover=on lead=off; mic-on; 09:59:59; 10:00:00; 10:01:00"
  echo "== Dismiss on the early notice: no full screen"; rem $SOLO "settings cover=on; 09:58:00; notice dismiss 1; 10:00:00"
}
rem_cancel_after_lead() {   # CASE-REM-29: cancelled after the lead mark, the read at 09:59:15 removes it: no red, no full screen
  rem $SOLO "settings cover=on; 09:58:00; 09:59:00; reload reminders-solo-cancelled.ics; 09:59:15; 10:00:00; 10:00:30"
}
rem_lead_edges() {   # CASE-REM-30
  echo "== 2 to 10 minutes with a meeting 6 minutes away: the notice at once"; rem $SOLO "settings cover=off; 09:54:00; settings lead=10"
  echo "== Off while a notice is open: it closes"; rem $SOLO "settings cover=off; 09:58:00; settings lead=off"
  echo "== lead made shorter while open: stays"; rem $SOLO "settings cover=off lead=10; 09:55:00; settings lead=2; 09:56:00"
  echo "== lead time 10, a meeting created 3 minutes before it starts (a read brings it in): the notice at once"; rem $SOLO "settings cover=off lead=10; 10:16:00; reload reminders-solo-moved.ics; 10:17:00"
  echo "== full screen turned on after the start: none"; rem $SOLO "settings cover=off; 10:00:30; settings cover=on; 10:00:40"
}
rem_account_change() {   # CASE-REM-31: Dismiss, then the meeting's account changes: never again
  rem $SOLO "label calendar=Work account=work@example.com; 09:58:00; notice dismiss 1; label calendar=Personal account=me@example.com; 09:59:00; 10:00:00"
}
rem_launch() {   # CASE-REM-32: launch at 10:01 and at 10:03 (the first look of a new run is a launch)
  echo "== launch at 10:01, full screen on"; rem $SOLO "settings cover=on; 10:01:00"
  echo "== launch at 10:01, full screen off"; rem $SOLO "settings cover=off; 10:01:00"
  echo "== launch at 10:03, full screen on"; rem $SOLO "settings cover=on; 10:03:00"
  echo "== launch at 10:12"; rem $SOLO "settings cover=on; 10:12:00"
}
rem_bar_title() {   # CASE-REM-33
  echo "== 10:29 while the 10:00 meetings run: the signal names the 10:30 one"; rem $ALL "settings cover=off; 10:27:00; 10:29:00; 10:30:00"
  echo "== two at 10:00: Title +1 · now; one click stops both"; rem $ALL "settings cover=off; 09:59:00; 10:00:00; click-bar@10:00:05; 10:00:10"
}
rem_mic() {   # CASE-REM-34
  echo "== sub-checkbox on: notice, reason logged"; rem $SOLO "settings cover=on lead=off; mic-on; 10:00:00"
  echo "== sub-checkbox off: full screen even with the microphone in use"; rem $SOLO "settings cover=on mic=off lead=off; mic-on; 10:00:00"
}
rem_display_sleep() {   # CASE-REM-27 (auto part): marks are held while the display sleeps or the screen is locked
  rem $SOLO "settings cover=on sound=Glass; 09:57:00; display-sleep; 09:58:00; 10:00:00; 10:00:30; display-wake; 10:00:40"
  echo "== woken at 10:03: notice only, no card"; rem $SOLO "settings cover=on sound=Glass; 09:57:00; lock; 10:00:00; unlock@10:03:00"
}
rem_many() {   # REQ-REM-09 and 36: more than three
  rem reminders-many.ics "settings cover=off; 13:58:00; 14:00:00"
}
rem_log_line() {   # the log line of each mark acted on: kind, a hash of the meeting key (no title), mark and shown times, delay
  rem $SOLO "settings cover=on; 09:57:30; 09:58:00; 09:59:00; 10:00:00" --log | grep -E "^[0-9]|log:"
}
rem_labels() {   # REQ-REM-03: calendar and account in the row
  rem $SOLO "label calendar=Work account=work@example.com; 09:58:00"
}
rem_key_table() {   # REQ-REM-32 key table, as the planner decides it (the panel only passes the key and the time since it appeared)
  "$BIN" --reminder-keys
}
rem_settings_text() { "$BIN" --settings-text reminders; }
rem_settings_clipping() { "$BIN" --clipping reminders; }
rem_preview() {   # the real views drawn offscreen: every picture and its size (1512x982 and 1920x1080 full screens, light and dark)
  local d="$SCRATCH/rem-pictures"; rm -rf "$d"
  "$BIN" --reminder-preview "$d"; local n; n=$(ls "$d"/*.png | wc -l | tr -d ' '); echo "$n pictures"; rm -rf "$d"
}
check rem-01-default-lead           rem $SOLO "09:57:00; 09:58:00; 10:00:00"
check rem-02-lead-times             rem_first_notice
check rem-03-notice-text            rem_text
check rem-04-countdown              rem $SOLO "settings cover=off; 09:58:00; 09:58:40; 09:59:00; 09:59:59; 10:00:00; 10:00:59; 10:01:00; 10:02:00; 10:09:00; 10:09:59; 10:10:00"
check rem-05-two-at-once            rem_two_at_once
check rem-06-join-routes            rem_routes
check rem-07-dismiss-persists       rem_dismiss
check rem-08-never-remind           rem_never
check rem-09-moved                  rem_moved
check rem-10-bar-notice-off         rem_bar_no_notice
check rem-11-click-stops-signal     rem_click
check rem-12-full-screen-keys       rem_full_keys
check rem-12-key-table              rem_key_table
check rem-13-snooze-once            rem_snooze
check rem-14-settings-file          rem_settings
# CASE-REM-04b: a click on a notice row (not on a button) opens the event's details through the same route as a menu row; the notice stays
rem_notice_details() { REM_NOW=2026-12-01T09:00:00+07:00 rem $ALL "settings cover=off; 09:58:00; notice details 1; 09:58:30"; }
check rem-04b-notice-details rem_notice_details
# CASE-REM-14b: the full screen is ON for someone whose older reminders.json says coverScreen false without a choice; a real choice is kept
rem_cover_default() {
  local h; h=$(mktemp -d "$SCRATCH/rem.XXXXXX")
  export NEXTCAL_NOW=2026-12-01T09:00:00+07:00   # a fixed day, so the event count does not depend on today
  echo "== no file"; NEXTCAL_HOME=$h NEXTCAL_ICS_FILE="$FIXTURES/$SOLO" "$BIN" --reminder-plan --steps "" | head -1
  echo '{"remindMinutes": 5, "coverScreen": false}' > "$h/reminders.json"
  echo "== older file, coverScreen false but never chosen"; NEXTCAL_HOME=$h NEXTCAL_ICS_FILE="$FIXTURES/$SOLO" "$BIN" --reminder-plan --steps "" | head -1
  echo '{"remindMinutes": 5, "coverScreen": false, "coverScreenChosen": true}' > "$h/reminders.json"
  echo "== chosen off"; NEXTCAL_HOME=$h NEXTCAL_ICS_FILE="$FIXTURES/$SOLO" "$BIN" --reminder-plan --steps "" | head -1
  rm -rf "$h"; unset NEXTCAL_NOW
}
check rem-14b-cover-default rem_cover_default
# CASE-REM-30b: Settings or a link on the card moves its meetings to the notice (not dismissed)
rem_full_to_notice() { rem $SOLO "10:00:00; key ,@0.9; 10:00:05"; }
check rem-30b-full-settings rem_full_to_notice
check rem-15-16-sleep-jump          rem_sleep
check rem-21-sound-once             rem_sound
check rem-22-back-to-back           rem_back_to_back
check rem-23-full-screen-rules      rem_full_rules
check rem-27-display-sleep-held     rem_display_sleep
check rem-29-cancel-after-lead      rem_cancel_after_lead
check rem-30-lead-edges             rem_lead_edges
check rem-31-account-change         rem_account_change
check rem-32-launch-rules           rem_launch
check rem-33-bar-title              rem_bar_title
check rem-34-mic-rule               rem_mic
check rem-09-36-more-than-three     rem_many
rem_one_alert() {   # CASE-REM-60: meetings that start in the same minute are one alert (REQ-REM-33, 34)
  echo "== two at 10:00 (and Coffee at 10:30): Dismiss on the card ends both everywhere; Coffee keeps its own reminder; a relaunch shows nothing again"; rem $ALL "settings cover=on; 09:58:00; 10:00:00; full dismiss@10:00:05; 10:00:06; relaunch@10:01:00; 10:01:30; 10:28:00"
  echo "== Join of the second meeting on the card: the whole alert ends, no notice left for the first"; rem $ALL "settings cover=on; 10:00:00; full join 2@10:00:05; 10:00:06"
  echo "== Return (Join of the first) on the card: the same"; rem $ALL "settings cover=on; 10:00:00; key return@1.0; 10:00:06"
  echo "== Snooze on the card: no notice and no menu bar signal during the minute, both come back with the card"; rem $ALL "settings cover=on; 10:00:00; full snooze@10:00:05; 10:00:30; 10:01:05; key esc@1.0; 10:01:30"
  echo "== the other way: Dismiss of one row in the early notice ends only that meeting; the card at 10:00 holds the other one"; rem $ALL "settings cover=on; 09:58:00; notice dismiss 1@09:58:30; 09:59:30; 10:00:00; full dismiss@10:00:05; 10:00:06"
  echo "== five at 14:00: the card shows three and +2; Dismiss All ends all five, none waits in the notice"; rem reminders-many.ics "settings cover=on; 14:00:00; full dismiss@14:00:05; 14:00:06"
  echo "== five at 14:00 and F at 14:01: +2 counts only the 14:00 meetings; Dismiss All of the 14:00 alert leaves F's own reminder"; rem reminders-many-next.ics "settings cover=on; 14:00:00; full snooze@14:00:05; 14:01:00; 14:01:05; key esc@1.0; 14:01:06; key esc@1.0; 14:01:10"
}
rem_one_alert_accounts() {   # the same with the two meetings in two accounts (Work and Personal)
  local h; h=$(mktemp -d "$SCRATCH/rem.XXXXXX")
  echo "== Dismiss on the card"; NEXTCAL_HOME=$h NEXTCAL_ICS_FILES="$ACC_A;$ACC_B" NEXTCAL_NOW=2026-12-01T09:00:00+07:00 "$BIN" --reminder-plan --steps "settings cover=on; 09:58:00; 10:00:00; full dismiss@10:00:05; 10:00:06"; rm -rf "$h"; h=$(mktemp -d "$SCRATCH/rem.XXXXXX")
  echo "== Join of the first on the card"; NEXTCAL_HOME=$h NEXTCAL_ICS_FILES="$ACC_A;$ACC_B" NEXTCAL_NOW=2026-12-01T09:00:00+07:00 "$BIN" --reminder-plan --steps "settings cover=on; 10:00:00; full join 1@10:00:05; 10:00:06"; rm -rf "$h"
}
check rem-60-one-alert             rem_one_alert
check rem-60b-one-alert-accounts   rem_one_alert_accounts
rem_join_shortcut() {   # CASE-REM-61: the join shortcut is held only while a reminder shows, joins the target and ends the whole alert (REQ-KEY-01 to 04); the shortcut is set explicitly because the default differs per system
  echo "== 1. one meeting: free at 09:57, held while the notice shows, the shortcut joins, free again"; rem $SOLO "settings shortcut=alt+meta+j; 09:57:00; 09:58:00; shortcut@09:58:30; 09:58:31"
  echo "== 2. no reminder: the shortcut is not held, the keys go to the app in front"; rem $SOLO "settings shortcut=alt+meta+j; 09:00:00; shortcut"
  echo "== 3. two at 10:00 on the card: the shortcut joins the first row and ends both meetings everywhere; Coffee at 10:30 still reminds"; rem $ALL "settings shortcut=alt+meta+j; settings cover=on; 09:58:00; 10:00:00; shortcut@10:00:05; 10:00:06; relaunch@10:01:00; 10:01:30; 10:28:00"
  echo "== 4. two at 10:00 in the early notice (cover off): the shortcut joins the first, both 10:00 meetings end, the signal ends"; rem $ALL "settings shortcut=alt+meta+j; settings cover=off; 09:58:00; shortcut@09:58:30; 09:58:31; 10:00:00"
  echo "== 5. signal only (lead off, cover off): held while the glow shows, joins, free"; rem $SOLO "settings shortcut=alt+meta+j; settings lead=off cover=off; 09:59:00; shortcut@09:59:10; 09:59:11"
  echo "== 6. off: the notice shows, the shortcut is not held"; rem $SOLO "settings shortcut=off; 09:58:00; shortcut@09:58:30"
  echo "== 7. taken by another app: the quiet line, not stolen, not held; after the reminder ends a new one holds it again"; rem $ALL "settings shortcut=alt+meta+j; shortcut-taken; 09:58:00; shortcut@09:58:30; notice dismiss-all@09:58:40; 09:58:50; 10:28:00; shortcut@10:28:10"
  echo "== 8. five at 14:00: the card shows A, B, C and +2; the shortcut joins A and all five end"; rem reminders-many.ics "settings shortcut=alt+meta+j; settings cover=on; 14:00:00; shortcut@14:00:05; 14:00:06"
}
check rem-61-join-shortcut         rem_join_shortcut
check join-shortcut-mac-table      "$BIN" --join-shortcut-table
check join-shortcut-mac-stored     "$BIN" --join-shortcut-stored
check join-shortcut-keycap         "$BIN" --join-keycap-lines
check rem-03-labels                 rem_labels
check rem-50-log-line               rem_log_line
check rem-02-notice-corners-clear  "$BIN" --notice-corner-check           # REQ-REM-02: the window behind the rounded card is clear (owner, 3 Dec)
check rem-42-screen-choice          "$BIN" --reminder-screens
check rem-14-settings-text          rem_settings_text
if rem_settings_text | grep -qE "OVER BUDGET"; then echo "FAILED   rem-14-settings-text-budget"; fail=1; else echo "ok       rem-14-settings-text-budget"; fi
check rem-14-settings-clipping      rem_settings_clipping
if rem_settings_clipping | grep -q CLIPPED; then echo "FAILED   rem-14-settings-clipping-none-cut-off"; fail=1; else echo "ok       rem-14-settings-clipping-none-cut-off"; fi
check rem-19-preview-pictures       rem_preview

# Report a Problem… (docs/spec-report-problem.md, docs/spec-report-form.md): the scrubber, the payload, the rows and the report text give the
# same bytes as shared/tests/report_reference.py (the C# core tests compare to the same goldens); the setup errors name the step; each
# step's test hook shows its own line.
check report-filter         "$BIN" --report-scrub-literals "$FIXTURES/report-log.txt" --text-only
check setup-errors          "$BIN" --setup-errors
# Install with NEXTCAL_FAKE_SETUP_FAIL fails at its start and runs nothing; an isolated copy (NEXTCAL_HOME) keeps its downloads in its own
# folder and never opens the setup script in Terminal (whose shell has the real home folder and caches)
check install-route         "$BIN" --install-route-check
# A guard per step: NEXTCAL_FAKE_SETUP_FAIL=<id> makes that step fail at its start. The early preparation runs twice (Sign In's retry
# is the second run) with a fake firefoxpwa and scratch folders: no window, no engine; each run must show the step's own line, the log
# line has the step id and no private detail, and the fake firefoxpwa never gets a command from the step that failed or after it.
setup_fail_guard() {   # id
  local t; t=$(mktemp -d); mkdir -p "$t/home" "$t/pwa/runtime/Firefox.app" "$t/apps"
  cat > "$t/firefoxpwa" <<FAKE
#!/bin/bash
echo "\$*" >> "$t/calls.log"
case "\$1 \$2" in
  "profile create") echo "Profile created: P1" ;;
  "site install") echo "Web app installed: S1" ;;
esac
FAKE
  chmod +x "$t/firefoxpwa"
  NEXTCAL_HOME="$t/home" NEXTCAL_PWA_DIR="$t/pwa" NEXTCAL_APPS_DIR="$t/apps" NEXTCAL_FIREFOXPWA="$t/firefoxpwa" NEXTCAL_FAKE_SETUP_FAIL="$1" \
    NEXTCAL_NOW=2026-12-01T09:00:00+07:00 "$BIN" --prep-run
  echo "log: $(grep -o 'setup failed: .*' "$t/home/manly-calendar.log" | head -1)"
  echo "firefoxpwa commands: $(cut -d' ' -f1,2 "$t/calls.log" 2>/dev/null | sort -u | tr '\n' ';')"
  rm -rf "$t"
}
for id in profile site settings first-start engine; do
  check "setup-fail-$id"   setup_fail_guard "$id"
done
if setup_fail_guard site | grep -qE "someone@example|$HOME"; then echo "FAILED   setup-fail-log-is-filtered"; fail=1; else echo "ok       setup-fail-log-is-filtered"; fi

# The report form (docs/spec-report-form.md). The scrubber: the rules table equals rules.json; every scrub case byte for byte with its counts,
# and scrubbing the result again removes nothing; the literals golden.
report_rules() {
  "$BIN" --report-rules | python3 -I -c '
import json, sys
mine = json.load(sys.stdin)
theirs = json.load(open(sys.argv[1], encoding="utf-8"))
want = {"version": theirs["version"], "rules": [{k: r[k] for k in ("id", "category", "pattern", "flags", "replacement")} for r in theirs["rules"]]}
print("rules table equals rules.json:", mine == want, "(%d rules)" % len(mine["rules"]))' "$ROOT/shared/tests/report-contract/rules.json"
}
check report-rules-match-contract report_rules
report_cases() {
  local d out removed again
  for d in "$ROOT"/shared/tests/report-contract/scrub-cases/*/; do
    out="$SCRATCH/case-out.txt"
    removed=$("$BIN" --report-scrub "$d/input.txt" --out "$out")
    python3 -I - "$d" "$out" "$removed" "$("$BIN" --report-scrub "$out" --out "$SCRATCH/case-again.txt")" "$SCRATCH/case-again.txt" <<'PY'
import json, os, sys
d, out, removed, again_removed, again = sys.argv[1:6]
rd = lambda p: open(p, 'rb').read()
text_ok = rd(out) == rd(os.path.join(d, 'expected.txt'))
counts_ok = json.loads(removed) == json.load(open(os.path.join(d, 'removed.json')))
again_ok = rd(again) == rd(out) and not any(json.loads(again_removed).values())
print('%s: text %s, counts %s, scrubbing again removes nothing %s' % (os.path.basename(d.rstrip('/')), text_ok, counts_ok, again_ok))
PY
  done
}
check report-scrub-cases    report_cases
check report-scrub-literals "$BIN" --report-scrub-literals "$FIXTURES/report-scrub-literals.txt"
# the proof of work (the test vector), the limits (a 40 000-line log), the crash marker
check mac-report-pow        "$BIN" --report-pow
check mac-report-limits     "$BIN" --report-limits
check mac-report-crash-marker "$BIN" --report-crash-marker "$SCRATCH"
# rows, report text and addresses: the reference's golden .txt; the payload as parsed JSON (both sides through python3 json)
for n in error menu after-crash feedback limits; do
  # the big scenario (limits): its goldens hold sizes and SHA-256 of the file texts (the reference makes that summary of our output)
  report_text_out() { "$BIN" --report-text "$FIXTURES/report-form-$n.json" > "$SCRATCH/text.out"; if [ "$n" = limits ]; then python3 -I "$ROOT/shared/tests/report_reference.py" --summarize text "$SCRATCH/text.out"; else cat "$SCRATCH/text.out"; fi; }
  check "report-form-$n" report_text_out
  report_payload() {
    "$BIN" --report-payload "$FIXTURES/report-form-$1.json" > "$SCRATCH/payload.json"
    if [ "$1" = limits ]; then python3 -I "$ROOT/shared/tests/report_reference.py" --summarize payload "$SCRATCH/payload.json" > "$SCRATCH/payload-s.json"; mv "$SCRATCH/payload-s.json" "$SCRATCH/payload.json"; fi
    python3 -I - "$SCRATCH/payload.json" "$EXPECTED/report-form-$1.json" <<'PY'
import json, sys
a, b = (json.dumps(json.load(open(p, encoding='utf-8')), sort_keys=True, ensure_ascii=False) for p in sys.argv[1:3])
print('payload equals the reference:', a == b)
PY
  }
  if [ "$(report_payload "$n")" = "payload equals the reference: True" ]; then echo "ok       report-form-$n-payload"; else echo "FAILED   report-form-$n-payload"; fail=1; fi
done

# Send: a fake service on 127.0.0.1 (python3): GET /v1/challenge gives a difficulty-8 challenge, POST /v1/report checks the proof of work,
# the body's shape and the scrubber version, records what it saw and answers a set status. NEXTCAL_REPORT_URL points the binary at it.
report_server() {   # status, body, dir: starts the fake service, writes its port to $dir/port
  cat > "$3/server.py" <<'PY'
import hashlib, http.server, json, os, re, secrets, sys, time
status, answer, d = int(sys.argv[1]), sys.argv[2], sys.argv[3]
issued = set()
KEYS = ['app', 'version', 'build', 'os', 'os_version', 'arch', 'translated', 'free_gb', 'trigger', 'stage', 'step', 'issues', 'user', 'files', 'scrubber_version', 'pow']
class H(http.server.BaseHTTPRequestHandler):
    def reply(self, code, obj):
        self.send_response(code); self.send_header('Content-Type', 'application/json'); self.end_headers(); self.wfile.write(json.dumps(obj).encode())
    def do_GET(self):
        if self.path != '/v1/challenge': return self.reply(404, {'error': 'no'})
        c = 'v1.8.%d.%s.%s' % (int(time.time() * 1000), secrets.token_hex(16), secrets.token_hex(32))
        issued.add(c); self.reply(200, {'challenge': c, 'difficulty': 8, 'expires_in': 600})
    def do_POST(self):
        body = self.rfile.read(int(self.headers.get('Content-Length', 0)))
        p = json.loads(body)
        problems = []
        if self.path != '/v1/report': problems.append('path')
        if self.headers.get('Content-Type') != 'application/json': problems.append('content-type')
        if not re.match(r'^CalendarDesk/\d+\.\d+\.\d+ \(macos\)$', self.headers.get('User-Agent', '')): problems.append('user-agent')
        if [k for k in p if k not in KEYS] or [k for k in KEYS if k not in p and k not in ('translated', 'free_gb')]: problems.append('keys')
        if 'website' in p: problems.append('website')
        c, n = p['pow']['challenge'], p['pow']['nonce']
        if c not in issued: problems.append('challenge not issued or used twice')
        issued.discard(c)
        h = hashlib.sha256((c + n).encode()).digest()
        if int.from_bytes(h, 'big') >> 248 != 0: problems.append('pow')
        if p['scrubber_version'] != '2' or p['app'] != 'calendar-desk' or p['os'] != 'macos': problems.append('fixed fields')
        if not re.match(r'^[0-9]{1,20}$', n): problems.append('nonce')
        if not all(set(f) == {'name', 'kind', 'text', 'removed'} and len(f['text'].encode()) <= 262144 for f in p['files']): problems.append('files')
        if len(body) > 1000000: problems.append('size')
        open(d + '/seen.txt', 'w').write('request ok: %s\n' % ('yes' if not problems else 'NO ' + ','.join(problems)))
        open(d + '/body.json', 'wb').write(body)
        self.reply(status, json.loads(answer))
    def log_message(self, *a): pass
s = http.server.HTTPServer(('127.0.0.1', 0), H)
open(d + '/port', 'w').write(str(s.server_address[1]))
s.serve_forever()
PY
  python3 -I "$3/server.py" "$1" "$2" "$3" & echo $! > "$3/pid"
  for _ in $(seq 1 50); do [ -s "$3/port" ] && break; sleep 0.1; done
}
report_send() {   # status, answer, [note], [email]: one send; prints the line the form shows and what the server saw
  local t; t=$(mktemp -d)
  report_server "$1" "$2" "$t"
  NEXTCAL_REPORT_URL="http://127.0.0.1:$(cat "$t/port")/v1/report" "$BIN" --report-send "${3:-}" "${4:-}"
  kill "$(cat "$t/pid")" 2>/dev/null; wait "$(cat "$t/pid")" 2>/dev/null || true
  [ -f "$t/seen.txt" ] && cat "$t/seen.txt"
  [ -f "$t/body.json" ] && python3 -I -c '
import json, sys
p = json.load(open(sys.argv[1], encoding="utf-8"))
print("message/email:", repr(p["user"]["message"]), repr(p["user"].get("email")))'  "$t/body.json"
  rm -rf "$t"
}
report_send_closed() {
  local port; port=$(python3 -I -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])')
  NEXTCAL_REPORT_URL="http://127.0.0.1:$port/v1/report" "$BIN" --report-send
}
check mac-report-send-201    report_send 201 '{"id":"R-TEST-1"}' "it broke after Sign In" "me@example.com"
check mac-report-send-400    report_send 400 '{"error":"Please keep to 3 links or fewer in your note."}'
check mac-report-send-429    report_send 429 '{"error":"Too many reports. Try again in an hour."}'
check mac-report-send-no-id  report_send 201 '{}'
check mac-report-send-500    report_send 500 '{"error":"boom"}'
check mac-report-send-closed-port report_send_closed

# Nothing in the suite touched the scratch HOME (every command ran with NEXTCAL_HOME set or its own home)
if [ -z "$(find "$HOME" -mindepth 1 2>/dev/null | head -1)" ]; then echo "ok       suite-leaves-home-empty"; else echo "FAILED   suite-leaves-home-empty"; find "$HOME" | head; fail=1; fi

exit $fail
