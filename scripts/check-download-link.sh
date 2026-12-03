#!/bin/bash
# Download-link gate: the README's Download links download the files of THIS version directly
# (https://github.com/manlybeachlabs/calendar-desk/releases/download/v<VERSION>/CalendarDesk-<VERSION>.dmg, and with
# CHECK_DOWNLOAD_ALSO the other systems' files, e.g. CalendarDesk-<VERSION>-windows-x64.msi).
# GitHub's releases/latest/download address does not work while the newest release is a pre-release, so the links name the
# version and must change with each release (docs/releasing.md). Every direct download link (.dmg, .msi, .deb, .rpm) and every
# link to one release (releases/tag/v...) in the given files must name the version.
#
#   scripts/check-download-link.sh [VERSION-file] [README] [other markdown files...]
#   CHECK_DOWNLOAD_ALSO="windows-x64.msi linux-x86_64.deb"   the README must also link CalendarDesk-<version>-<each>
#   CHECK_REPO_RELEASE_VERSION=x.y.z                          check against this version instead of the VERSION file: for the
#                                                            weeks a release is prepared, before the release bumps VERSION
# Prints one line per problem and exits 1 when there is any; prints nothing and exits 0 otherwise.
set -uo pipefail
VERSION_FILE="${1:-VERSION}"; README="${2:-README.md}"; shift 2 2>/dev/null || shift $#
OTHERS=("$@"); [ $# -gt 0 ] || OTHERS=(docs/install.md)
v="${CHECK_REPO_RELEASE_VERSION:-$(tr -d '[:space:]' < "$VERSION_FILE")}"
base="https://github.com/manlybeachlabs/calendar-desk/releases/download/v$v"
want="$base/CalendarDesk-$v.dmg"
tag="https://github.com/manlybeachlabs/calendar-desk/releases/tag/v$v"
bad=0
grep -qF "$want" "$README" || { echo "$README: no direct Download link for version $v (want $want)"; bad=1; }
for suffix in ${CHECK_DOWNLOAD_ALSO:-}; do
  w="$base/CalendarDesk-$v-$suffix"
  grep -qF "$w" "$README" || { echo "$README: no direct Download link for version $v (want $w)"; bad=1; }
done
for f in "$README" ${OTHERS[@]+"${OTHERS[@]}"}; do
  [ -f "$f" ] || continue
  grep -noE 'https://github\.com/manlybeachlabs/calendar-desk/releases/(download/[^/ )"]+/[^ )"]*\.(dmg|msi|deb|rpm)|latest/download[^ )"]*|tag/[^ )"#]+)' "$f" | while IFS= read -r hit; do
    url="${hit#*:}"
    case "$url" in
      "$want"|"$tag") ;;
      "$base/CalendarDesk-$v-"*) ;;   # another system's file of this version
      *) echo "$f:${hit%%:*}: release link does not match VERSION $v: $url" ;;
    esac
  done | grep . && bad=1
done
exit "$bad"
