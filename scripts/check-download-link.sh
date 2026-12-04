#!/bin/bash
# Download-link gate: the README's Download links download the files of THIS version directly
# (https://github.com/manlybeachlabs/calendar-desk/releases/download/v<VERSION>/CalendarDesk-<VERSION>.dmg, and with
# CHECK_DOWNLOAD_ALSO the other systems' files, e.g. CalendarDesk-<VERSION>-windows-x64.msi).
# GitHub's releases/latest/download address does not work while the newest release is a pre-release, so the links name the
# version and must change with each release (docs/releasing.md). Every direct download link (.dmg, .msi, .deb, .rpm, .tar.gz) and
# every link to one release (releases/tag/v...) in the given files must name the version. A file announced as "coming in <version>"
# must be linked once VERSION is that version: the mark "coming in <VERSION>" left in any of the files is a problem.
#
#   scripts/check-download-link.sh [VERSION-file] [README] [other markdown files...]
#   CHECK_DOWNLOAD_ALSO="windows-x64.msi linux-x86_64.deb"   the README must also link CalendarDesk-<version>-<each>
#   CHECK_DOWNLOAD_ALSO=auto   the files of that version: after 0.3.0 Windows x64 and arm64 (.msi), Linux x86_64 and aarch64 (.deb,
#                              .rpm, .tar.gz); 0.3.0 and before Windows x64, Linux x86_64 .deb and .rpm
# Prints one line per problem and exits 1 when there is any; prints nothing and exits 0 otherwise.
set -uo pipefail
VERSION_FILE="${1:-VERSION}"; README="${2:-README.md}"; shift 2 2>/dev/null || shift $#
OTHERS=("$@"); [ $# -gt 0 ] || OTHERS=(docs/install.md)
v="$(tr -d '[:space:]' < "$VERSION_FILE")"
base="https://github.com/manlybeachlabs/calendar-desk/releases/download/v$v"
want="$base/CalendarDesk-$v.dmg"
tag="https://github.com/manlybeachlabs/calendar-desk/releases/tag/v$v"
also="${CHECK_DOWNLOAD_ALSO:-}"
if [ "$also" = auto ]; then
  IFS=. read -r ma mi pa <<<"$v"
  if [ "$ma" -gt 0 ] || [ "$mi" -gt 3 ] || { [ "$mi" -eq 3 ] && [ "$pa" -gt 0 ]; }; then
    also="windows-x64.msi windows-arm64.msi linux-x86_64.deb linux-aarch64.deb linux-x86_64.rpm linux-aarch64.rpm linux-x86_64.tar.gz linux-aarch64.tar.gz"
  else also="windows-x64.msi linux-x86_64.deb linux-x86_64.rpm"; fi
fi
bad=0
grep -qF "$want" "$README" || { echo "$README: no direct Download link for version $v (want $want)"; bad=1; }
for suffix in $also; do
  w="$base/CalendarDesk-$v-$suffix"
  grep -qF "$w" "$README" || { echo "$README: no direct Download link for version $v (want $w)"; bad=1; }
done
for f in "$README" ${OTHERS[@]+"${OTHERS[@]}"}; do
  [ -f "$f" ] || continue
  grep -noE 'https://github\.com/manlybeachlabs/calendar-desk/releases/(download/[^/ )"]+/[^ )"]*\.(dmg|msi|deb|rpm|tar\.gz)|latest/download[^ )"]*|tag/[^ )"#]+)' "$f" | while IFS= read -r hit; do
    url="${hit#*:}"
    case "$url" in
      "$want"|"$tag") ;;
      "$base/CalendarDesk-$v-"*) ;;   # another system's file of this version
      *) echo "$f:${hit%%:*}: release link does not match VERSION $v: $url" ;;
    esac
  done | grep . && bad=1
done
for f in "$README" ${OTHERS[@]+"${OTHERS[@]}"}; do
  [ -f "$f" ] || continue
  grep -nF "coming in $v)" "$f" | cut -d: -f1 | while read -r n; do echo "$f:$n: still says \"coming in $v\": $v is this version, link its file instead"; done | grep . && bad=1
done
exit "$bad"
