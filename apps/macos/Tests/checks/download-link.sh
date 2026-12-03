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
# The same gate for every system's file (CHECK_DOWNLOAD_ALSO) and for a release being prepared (CHECK_REPO_RELEASE_VERSION).
download_link_all_systems() {
  local d; d="$(mktemp -d)"; echo 9.8.6 > "$d/VERSION"
  local b="https://github.com/manlybeachlabs/calendar-desk/releases/download/v9.8.7/CalendarDesk-9.8.7"
  printf '[Mac](%s.dmg) [Windows](%s-windows-x64.msi) [deb](%s-linux-x86_64.deb) [rpm](%s-linux-x86_64.rpm)\n' "$b" "$b" "$b" "$b" > "$d/all.md"
  printf '[Mac](%s.dmg) [deb](%s-linux-x86_64.deb)\n' "$b" "$b" > "$d/nowin.md"
  printf '[Mac](%s.dmg) [Windows](https://github.com/manlybeachlabs/calendar-desk/releases/download/v9.8.6/CalendarDesk-9.8.6-windows-x64.msi)\n' "$b" > "$d/oldwin.md"
  : > "$d/empty.md"
  local also="windows-x64.msi linux-x86_64.deb linux-x86_64.rpm"
  for c in all nowin oldwin; do
    out=$(CHECK_REPO_RELEASE_VERSION=9.8.7 CHECK_DOWNLOAD_ALSO="$also" "$ROOT/scripts/check-download-link.sh" "$d/VERSION" "$d/$c.md" "$d/empty.md" 2>&1); rc=$?
    echo "$c (coming 9.8.7): exit $rc"; [ -n "$out" ] && printf '%s\n' "$out" | sed "s#$d/##g"
  done
  out=$(CHECK_DOWNLOAD_ALSO="$also" "$ROOT/scripts/check-download-link.sh" "$d/VERSION" "$d/all.md" "$d/empty.md" 2>&1); rc=$?
  echo "all (VERSION 9.8.6): exit $rc"; [ -n "$out" ] && printf '%s\n' "$out" | sed "s#$d/##g" | head -2
  rm -rf "$d"
}
check download-link-all-systems download_link_all_systems
