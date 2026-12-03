# Script hygiene. Sourced by Tests/run.sh; only defines functions and calls check.

# Under `set -o pipefail`, `cmd | grep -q x` can fail even when x is there: grep -q exits at the first match, cmd gets SIGPIPE and the
# pipeline reports its failure. Two release checks broke this way. This lists every such line in the scripts that set pipefail.
# Accepted today: the osascript line in scripts/build-release.sh, inside a retry loop that only waits for the disk image to show up;
# a missed match there just means one more try after half a second, and osascript's output is a few bytes, so it is harmless.
pipefail_grep_q() {
  local f
  for f in scripts/*.sh; do
    grep -q 'pipefail' "$f" || continue
    grep -E '\|[[:space:]]*e?grep[[:space:]]+(-[A-Za-z]*q[A-Za-z]*|--quiet|--silent)([[:space:]]|$)' "$f" \
      | grep -vE '^[[:space:]]*#' | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//' | sed "s|^|$f: |" || true
  done
}
check rel-14-pipefail-grep-q pipefail_grep_q
if diff <(pipefail_grep_q) Tests/expected/rel-14-pipefail-grep-q.txt >/dev/null 2>&1; then echo "ok       rel-14-pipefail-grep-q-only-known"
else echo "FAILED   rel-14-pipefail-grep-q-only-known"; fail=1; fi
