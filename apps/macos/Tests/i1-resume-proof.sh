#!/bin/bash
# Proof that the engine download resumes: runs only the download part of the real install script (no app, no install, nothing outside a temp folder).
#   A. a local server is stopped in the middle of the file and started again: the download resumes at the byte where it stopped
#   B. the real Mozilla address: curl is killed after ~3 s (the script's own loop resumes), then the whole run is killed and run again (resumes from the .part file)
# Usage: Tests/i1-resume-proof.sh [skip-real]      Writes to stdout; the temp folder is deleted at the end.
set -u
cd "$(dirname "$0")/.."
FIXTURES=$(cd ../.. && pwd)/shared/tests/fixtures
BIN=.build/release/CalendarDesk
T=$(mktemp -d); trap 'pkill -f "$T/" 2>/dev/null; rm -rf "$T"' EXIT
mkdir -p "$T/home"
NEXTCAL_HOME="$T/settings" NEXTCAL_PWA_DIR="$T/pwa" NEXTCAL_FAKE_DEPS=missing:runtime "$BIN" --print-install-script > "$T/full.sh"
# only the download functions: from CACHE= to the first echo of the script
awk '/^CACHE=/{p=1} /^echo .Setting up Calendar Desk/{p=0} p' "$T/full.sh" > "$T/dl.sh"
size_of() { [ -f "$1" ] && stat -f %z "$1" || echo 0; }
runner() {   # file: a script that runs the download part
  cat > "$T/run-dl.sh" <<RUN
#!/bin/bash
export HOME="$T/home"
. "$1"
start_engine_download
wait_engine_download
echo "run finished, status \$?"
RUN
}
CACHEDIR="$T/home/Library/Caches/CalendarDesk"

echo "=== A. local server, stopped in the middle of the file and started again"
head -c 8388608 /dev/urandom > "$T/source.dmg"
PORT=$((20000 + RANDOM % 20000)); SLOG="$T/server.log"; : > "$SLOG"
# the local server speaks http, not https: only for this test, the copy of the functions accepts http addresses
sed "s#^MOZ_URL=.*#MOZ_URL='http://127.0.0.1:$PORT/?product=firefox-latest-ssl\&os=osx'#; s#https://\*) ;;#http://*|https://*) ;;#" "$T/dl.sh" > "$T/dl-local.sh"
python3 "$FIXTURES/range-server.py" $PORT "$T/source.dmg" "$SLOG" 2000000 & SPID=$!
sleep 1
runner "$T/dl-local.sh"; bash "$T/run-dl.sh" > "$T/run.out" 2>&1 & RPID=$!
t0=$(date +%s); killed=0; restarted=0; stopsize=0
while kill -0 $RPID 2>/dev/null; do
  sz=$(size_of "$CACHEDIR/firefox.dmg.part"); now=$(( $(date +%s) - t0 ))
  echo "t=${now}s .part=$sz"
  if [ $killed = 0 ] && [ "$sz" -gt 2500000 ]; then kill -9 $SPID; wait $SPID 2>/dev/null; killed=1; stopsize=$sz; echo "-- server stopped at .part=$sz (the connection drops)"; t_kill=$now; fi
  if [ $killed = 1 ] && [ $restarted = 0 ] && [ $((now - t_kill)) -ge 4 ]; then
    python3 "$FIXTURES/range-server.py" $PORT "$T/source.dmg" "$SLOG" 2000000 & SPID=$!; restarted=1; echo "-- server started again"; fi
  [ $now -gt 90 ] && { echo "timeout"; break; }
  sleep 1
done
cat "$T/run.out"
echo "server saw these requests:"; sed 's/^/   /' "$SLOG"
final=$(size_of "$CACHEDIR/firefox.dmg")
echo "final size $final, source size $(size_of "$T/source.dmg"), identical bytes: $(cmp -s "$CACHEDIR/firefox.dmg" "$T/source.dmg" && echo yes || echo NO)"
echo "the second GET started at the byte where the first one stopped (>= $stopsize): $(grep 'GET file' "$SLOG" | sed -n 2p)"
kill $SPID 2>/dev/null; wait 2>/dev/null
rm -rf "$CACHEDIR"

[ "${1:-}" = skip-real ] && exit 0
echo
echo "=== B. the real Mozilla address (download.mozilla.org, Firefox for macOS)"
runner "$T/dl.sh"
total=$(curl -sIL --max-time 30 "$(curl -sIL -o /dev/null -w '%{url_effective}' --max-time 30 'https://download.mozilla.org/?product=firefox-latest-ssl&os=osx')" | tr -d '\r' | awk 'tolower($1)=="content-length:" {v=$2} END {print v}')
echo "Content-Length reported by the server: $total"
bash "$T/run-dl.sh" > "$T/run1.out" 2>&1 & RPID=$!
t0=$(date +%s); prev=0
for i in $(seq 1 8); do sz=$(size_of "$CACHEDIR/firefox.dmg.part"); echo "run 1, t=$(( $(date +%s) - t0 ))s .part=$sz"; [ "$sz" -lt "$prev" ] && echo "SHRANK"; prev=$sz; [ $i = 3 ] && { pkill -f "firefox.dmg.part" ; echo "-- curl killed at .part=$sz (the script's loop waits 2 s and resumes)"; }; sleep 1; done
echo "-- the whole run killed at .part=$(size_of "$CACHEDIR/firefox.dmg.part")"
pkill -f "$T/"; sleep 1
s1=$(size_of "$CACHEDIR/firefox.dmg.part"); echo ".part kept on disk: $s1 bytes"
bash "$T/run-dl.sh" > "$T/run2.out" 2>&1 & RPID=$!
t0=$(date +%s); first=""
while kill -0 $RPID 2>/dev/null; do
  sz=$(size_of "$CACHEDIR/firefox.dmg.part"); [ -f "$CACHEDIR/firefox.dmg" ] && sz=$(size_of "$CACHEDIR/firefox.dmg")
  [ -z "$first" ] && { first=$sz; echo "run 2 first look: $sz (>= $s1: $([ "$sz" -ge "$s1" ] && echo yes || echo NO))"; }
  echo "run 2, t=$(( $(date +%s) - t0 ))s size=$sz"
  [ $(( $(date +%s) - t0 )) -gt 400 ] && { echo timeout; break; }
  sleep 5
done
cat "$T/run2.out"
final=$(size_of "$CACHEDIR/firefox.dmg")
echo "final size $final, Content-Length $total: $([ "$final" = "$total" ] && echo equal || echo DIFFERENT)"
echo "disk image readable: $(hdiutil imageinfo "$CACHEDIR/firefox.dmg" 2>&1 | grep -m1 -E 'Format:|Format Description' )"
