#!/bin/bash
# Download-link gate: the README's Download button downloads the disk image of THIS version directly
# (https://github.com/manlybeachlabs/calendar-desk/releases/download/v<VERSION>/CalendarDesk-<VERSION>.dmg).
# GitHub's releases/latest/download address does not work while the newest release is a pre-release, so the link names the
# version and must change with each release (docs/releasing.md). Every direct DMG link and every link to one
# release (releases/tag/v...) in the given files must name VERSION.
#
#   scripts/check-download-link.sh [VERSION-file] [README] [other markdown files...]
# Prints one line per problem and exits 1 when there is any; prints nothing and exits 0 otherwise.
set -uo pipefail
VERSION_FILE="${1:-VERSION}"; README="${2:-README.md}"; shift 2 2>/dev/null || shift $#
OTHERS=("$@"); [ $# -gt 0 ] || OTHERS=(docs/install.md)
v="$(tr -d '[:space:]' < "$VERSION_FILE")"
want="https://github.com/manlybeachlabs/calendar-desk/releases/download/v$v/CalendarDesk-$v.dmg"
tag="https://github.com/manlybeachlabs/calendar-desk/releases/tag/v$v"
bad=0
grep -qF "$want" "$README" || { echo "$README: no direct Download link for version $v (want $want)"; bad=1; }
for f in "$README" ${OTHERS[@]+"${OTHERS[@]}"}; do
  [ -f "$f" ] || continue
  grep -noE 'https://github\.com/manlybeachlabs/calendar-desk/releases/(download/[^/ )"]+/[^ )"]*\.dmg|latest/download[^ )"]*|tag/[^ )"#]+)' "$f" | while IFS= read -r hit; do
    url="${hit#*:}"
    [ "$url" = "$want" ] || [ "$url" = "$tag" ] || echo "$f:${hit%%:*}: release link does not match VERSION $v: $url"
  done | grep . && bad=1
done
exit "$bad"
