#!/bin/bash
# Proof on a Mac with Apple silicon that the Calendar window never runs through Rosetta (needs the screen: it opens windows).
# Everything is isolated: a test copy with its own bundle id, scratch folders (FFPWA_USERDATA too), a local test page (no Google,
# no sign-in). The installed Calendar Desk, its Calendar window and its firefoxpwa data are never touched: only processes whose
# command line holds the scratch folder are listed and closed.
#   before     the 0.2 way: an Intel firefoxpwa starts the window             -> Firefox runs through Rosetta (its bar shows)
#   after      the test copy started through Rosetta opens the window, with an Intel firefoxpwa first on PATH and as Homebrew's
#                                                                           -> only the copy's own firefoxpwa runs, natively
#   launcher   the app file's starter run through Rosetta (the Dock, Spotlight)   -> natively
# Usage (from a clone of the repository, on the branch to prove):
#   apps/macos/Tests/rosetta-proof.sh [work folder, default /tmp/rosetta-proof]
# Writes <work>/<case>/ps.txt (each process: Apple (native) or Intel (Rosetta), from the process flag P_TRANSLATED, since macOS's
# ps has no processor column), <work>/<case>/screen.png and <work>/summary.txt.
set -uo pipefail
cd "$(dirname "$0")/.."   # apps/macos
W=${1:-/tmp/rosetta-proof}
[ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ] || { echo "needs a Mac with Apple silicon"; exit 1; }
arch -x86_64 /usr/bin/true 2>/dev/null || { echo "needs Rosetta (softwareupdate --install-rosetta)"; exit 1; }
rm -rf "$W"; mkdir -p "$W"/{www,pwa/runtime,home,apps,engine,fakebrew/bin}

# 1. firefoxpwa for the test copy: built from source when rustup is there, else taken from the installed Calendar Desk.
if command -v rustup >/dev/null; then FIREFOXPWA_DIR=$(scripts/build-firefoxpwa.sh --print | tail -1)
else
  I="/Applications/Calendar Desk.app"
  [ -x "$I/Contents/Helpers/firefoxpwa" ] || { echo "no rustup and no firefoxpwa in $I"; exit 1; }
  FIREFOXPWA_DIR=$W/firefoxpwa; mkdir -p "$FIREFOXPWA_DIR"
  cp "$I/Contents/Helpers/firefoxpwa" "$FIREFOXPWA_DIR/"; cp -R "$I/Contents/Resources/firefoxpwa/userchrome" "$FIREFOXPWA_DIR/"
  cp "$I/Contents/Resources/firefoxpwa/LICENSE" "$I/Contents/Resources/firefoxpwa/SOURCE.txt" "$FIREFOXPWA_DIR/"; echo "taken from $I" > "$FIREFOXPWA_DIR/.pins"
fi
# 2. the test copy (universal, own bundle id, scratch folders)
FIREFOXPWA_DIR=$FIREFOXPWA_DIR CD_BUNDLE_ID=com.manlybeachlabs.calendar.rosettatest CD_APP_NAME="Calendar Desk Rosetta Test" \
  CD_TEST_ENV="NEXTCAL_HOME=$W/home;NEXTCAL_PWA_DIR=$W/pwa;NEXTCAL_APPS_DIR=$W/apps;NEXTCAL_ENGINE_DIR=$W/engine;NEXTCAL_NO_LOGIN_ITEM=1" \
  scripts/build-release.sh --app-only >"$W/build.log" 2>&1 || { tail -20 "$W/build.log"; exit 1; }
APP="$PWD/dist/Calendar Desk Rosetta Test.app"; P="$APP/Contents/Helpers/firefoxpwa"
export FFPWA_USERDATA=$W/pwa
# 3. a runtime cloned from a Firefox already on the Mac (read only; a clone on APFS), a local page, the web app
for F in "$HOME/Library/Application Support/firefoxpwa/runtime/Firefox.app" "$HOME/Library/Application Support/Calendar Desk/Engine/Firefox.app" /Applications/Firefox.app; do
  [ -d "$F" ] && { cp -cR "$F" "$W/pwa/runtime/Firefox.app" 2>/dev/null || ditto "$F" "$W/pwa/runtime/Firefox.app"; break; }
done
[ -d "$W/pwa/runtime/Firefox.app" ] || { echo "no Firefox.app to clone"; exit 1; }
echo '<!doctype html><title>Rosetta proof</title><link rel="manifest" href="manifest.json"><body style="font:28px -apple-system;padding:40px">Calendar window test page (local, no Google)' > "$W/www/index.html"
echo '{"name":"Rosetta Proof","short_name":"Rosetta Proof","start_url":"/?calendar.google.com","display":"standalone","icons":[]}' > "$W/www/manifest.json"
PORT=8765; (cd "$W/www" && exec python3 -m http.server $PORT --bind 127.0.0.1 >"$W/http.log" 2>&1) & HTTP=$!
trap 'kill $HTTP 2>/dev/null' EXIT; sleep 1
FFPWA_SYSDATA="$APP/Contents/Resources/firefoxpwa" FFPWA_EXECUTABLES="$APP/Contents/Helpers" "$P" site install "http://127.0.0.1:$PORT/manifest.json" \
  --document-url "http://127.0.0.1:$PORT/" --name "Rosetta Proof" --no-system-integration >"$W/install.log" 2>&1 || { cat "$W/install.log"; exit 1; }
SITE=$(python3 -c 'import json,sys;print(next(iter(json.load(open(sys.argv[1]))["sites"])))' "$W/pwa/config.json")
# an Intel firefoxpwa (the 0.2 way, an Intel Homebrew): our own one, forced to run through Rosetta
printf '#!/bin/sh\nexec /usr/bin/arch -x86_64 %q "$@"\n' "$P" > "$W/fakebrew/bin/firefoxpwa"; chmod +x "$W/fakebrew/bin/firefoxpwa"

ours() { pgrep -f "$W/pwa" ; }
kind() { local f; f=$(ps -o flags= -p "$1" | tr -d ' '); [ -n "$f" ] || return; [ $(( 0x$f & 0x20000 )) -ne 0 ] && echo "Intel (Rosetta)" || echo "Apple (native)"; }
run_case() {   # name, command...
  local name=$1; shift; mkdir -p "$W/$name"
  "$@" >"$W/$name/launch.log" 2>&1 &
  for _ in $(seq 1 60); do [ -n "$(ours)" ] && break; sleep 0.5; done; sleep 8
  { echo "# $name $(date +%H:%M:%S)"; for p in $(ours); do echo "$p  $(kind "$p")  $(ps -o command= -p "$p" | cut -c1-150)"; done; } | tee "$W/$name/ps.txt"
  screencapture -x "$W/$name/screen.png"
  for p in $(ours); do kill "$p" 2>/dev/null; done; sleep 3; for p in $(ours); do kill -9 "$p" 2>/dev/null; done
  echo "$name: $(grep -c 'Intel (Rosetta)' "$W/$name/ps.txt") through Rosetta, $(grep -c 'Apple (native)' "$W/$name/ps.txt") native" >> "$W/summary.txt"
  sleep 2
}
run_case before env FFPWA_SYSDATA="$APP/Contents/Resources/firefoxpwa" FFPWA_EXECUTABLES="$APP/Contents/Helpers" \
  "$W/fakebrew/bin/firefoxpwa" site launch --direct-launch "$SITE"
# (before the launcher case: with an app file in place, a cold start would go through LaunchServices, which drops FFPWA_USERDATA)
run_case after env PATH="$W/fakebrew/bin:$PATH" NEXTCAL_HOMEBREW_FIREFOXPWA="$W/fakebrew/bin/firefoxpwa" \
  /usr/bin/arch -x86_64 "$APP/Contents/MacOS/CalendarDesk" --open-calendar
# the app file's starter exactly as the copy writes it at its start (into a scratch app file); its --calendar-desk-firefoxpwa line
# runs before its `open` line, so nothing is started through LaunchServices (which would not pass FFPWA_USERDATA on)
A="$W/apps/Rosetta Proof.app"; mkdir -p "$A/Contents/MacOS"
printf '<plist><dict><key>CFBundleIdentifier</key><string>FFPWA-%s</string></dict></plist>' "$SITE" > "$A/Contents/Info.plist"
printf '#!/bin/sh\nexec /usr/bin/arch -x86_64 %q site launch --direct-launch %q "$@"\n' "$P" "$SITE" > "$A/Contents/MacOS/loader"; chmod +x "$A/Contents/MacOS/loader"
"$APP/Contents/MacOS/CalendarDesk" --apply-starter > "$W/apply-starter.log" 2>&1
cp "$A/Contents/MacOS/loader" "$W/loader-written.sh"
grep -q -- '--calendar-desk-firefoxpwa' "$A/Contents/MacOS/loader" || { echo "the starter was not written:"; cat "$W/apply-starter.log" "$A/Contents/MacOS/loader"; exit 1; }
run_case launcher /usr/bin/arch -x86_64 /bin/sh "$A/Contents/MacOS/loader" --calendar-desk-firefoxpwa
cat "$W/summary.txt"
