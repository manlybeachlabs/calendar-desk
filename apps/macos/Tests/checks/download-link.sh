# The Download link gate (scripts/check-download-link.sh): right version passes; an old version, releases/latest and no link fail.
# Sourced by Tests/run.sh; only calls check.
download_link_cases() {
  local d; d="$(mktemp -d)"; echo 9.8.7 > "$d/VERSION"
  local good="https://github.com/manlybeachlabs/calendar-desk/releases/download/v9.8.7/CalendarDesk-9.8.7.dmg"
  printf '[Download](%s) [notes](https://github.com/manlybeachlabs/calendar-desk/releases/tag/v9.8.7)\n' "$good" > "$d/ok.md"
  printf '[Download](%s)\n[old](https://github.com/manlybeachlabs/calendar-desk/releases/download/v9.8.6/CalendarDesk-9.8.6.dmg)\n' "$good" > "$d/old.md"
  printf '[Download](https://github.com/manlybeachlabs/calendar-desk/releases/latest/download/CalendarDesk-9.8.7.dmg)\n' > "$d/latest.md"
  printf '[Download](https://github.com/manlybeachlabs/calendar-desk/releases)\n' > "$d/none.md"
  printf '[Download](%s) [notes](https://github.com/manlybeachlabs/calendar-desk/releases/tag/v9.8.6)\n' "$good" > "$d/oldtag.md"
  : > "$d/empty.md"
  for c in ok old latest none oldtag; do
    out=$("$ROOT/scripts/check-download-link.sh" "$d/VERSION" "$d/$c.md" "$d/empty.md" 2>&1); rc=$?
    echo "$c: exit $rc"; [ -n "$out" ] && printf '%s\n' "$out" | sed "s#$d/##g"
  done
  rm -rf "$d"
}
check download-link download_link_cases
# The same gate for every system's file (CHECK_DOWNLOAD_ALSO).
download_link_all_systems() {
  local d; d="$(mktemp -d)"; echo 9.8.6 > "$d/VERSION"; echo 9.8.7 > "$d/VERSION-new"
  local b="https://github.com/manlybeachlabs/calendar-desk/releases/download/v9.8.7/CalendarDesk-9.8.7"
  printf '[Mac](%s.dmg) [Windows](%s-windows-x64.msi) [deb](%s-linux-x86_64.deb) [rpm](%s-linux-x86_64.rpm)\n' "$b" "$b" "$b" "$b" > "$d/all.md"
  printf '[Mac](%s.dmg) [deb](%s-linux-x86_64.deb)\n' "$b" "$b" > "$d/nowin.md"
  printf '[Mac](%s.dmg) [Windows](https://github.com/manlybeachlabs/calendar-desk/releases/download/v9.8.6/CalendarDesk-9.8.6-windows-x64.msi)\n' "$b" > "$d/oldwin.md"
  : > "$d/empty.md"
  local also="windows-x64.msi linux-x86_64.deb linux-x86_64.rpm"
  for c in all nowin oldwin; do
    out=$(CHECK_DOWNLOAD_ALSO="$also" "$ROOT/scripts/check-download-link.sh" "$d/VERSION-new" "$d/$c.md" "$d/empty.md" 2>&1); rc=$?
    echo "$c (VERSION 9.8.7): exit $rc"; [ -n "$out" ] && printf '%s\n' "$out" | sed "s#$d/##g"
  done
  out=$(CHECK_DOWNLOAD_ALSO="$also" "$ROOT/scripts/check-download-link.sh" "$d/VERSION" "$d/all.md" "$d/empty.md" 2>&1); rc=$?
  echo "all (VERSION 9.8.6): exit $rc"; [ -n "$out" ] && printf '%s\n' "$out" | sed "s#$d/##g" | head -2
  rm -rf "$d"
}
check download-link-all-systems download_link_all_systems
# CHECK_DOWNLOAD_ALSO=auto: three files for 0.3.0, the nine of every system and CPU after it (.tar.gz too); a "coming in <VERSION>"
# mark left once VERSION is that version fails.
download_link_auto() {
  local d; d="$(mktemp -d)"; echo 0.3.0 > "$d/V030"; echo 0.3.1 > "$d/V031"
  local b0="https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.0/CalendarDesk-0.3.0"
  local b1="https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.1/CalendarDesk-0.3.1" s
  printf '[Mac](%s.dmg) [Windows](%s-windows-x64.msi) [deb](%s-linux-x86_64.deb) [rpm](%s-linux-x86_64.rpm) `CalendarDesk-<version>-windows-arm64.msi` (coming in 0.3.1)\n' "$b0" "$b0" "$b0" "$b0" > "$d/three.md"
  { printf '[Mac](%s.dmg)' "$b1"; for s in windows-x64.msi windows-arm64.msi linux-x86_64.deb linux-aarch64.deb linux-x86_64.rpm linux-aarch64.rpm linux-x86_64.tar.gz linux-aarch64.tar.gz; do printf ' [f](%s-%s)' "$b1" "$s"; done; echo; } > "$d/nine.md"
  { cat "$d/nine.md"; echo 'Windows ARM64: `CalendarDesk-<version>-windows-arm64.msi` (coming in 0.3.1)'; } > "$d/mark.md"
  sed "s#$b1-linux-aarch64.tar.gz#$b0-linux-aarch64.tar.gz#" "$d/nine.md" > "$d/oldtgz.md"
  : > "$d/empty.md"
  for c in V030:three V031:three V031:nine V031:mark V031:oldtgz; do
    out=$(CHECK_DOWNLOAD_ALSO=auto "$ROOT/scripts/check-download-link.sh" "$d/${c%%:*}" "$d/${c#*:}.md" "$d/empty.md" 2>&1); rc=$?
    echo "${c#*:} (VERSION $(cat "$d/${c%%:*}")): exit $rc"; [ -n "$out" ] && printf '%s\n' "$out" | sed "s#$d/##g" | sed 's#https://github.com/manlybeachlabs/calendar-desk/releases/download/#…/#'
  done
  rm -rf "${d:?}"
}
check download-link-auto download_link_auto
