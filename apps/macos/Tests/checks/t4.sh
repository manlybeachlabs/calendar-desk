# T4: menu bar item and dropdown. Sourced by Tests/run.sh; only calls check.

# a 12-hour clock: bar, rows and the "Updated" line follow it (the day name stays English)
check menu-12h              env NEXTCAL_LOCALE=en_US NEXTCAL_NOW=2026-12-01T09:00:00+07:00 "$BIN" --menu

# signed out (401) and refused (403): the status line has the "Sign In Again…" item under it
signed_out() {
  local s t
  for s in 401 403; do
    t=$(mktemp -d)
    echo "== live answers $s, no private address"
    NEXTCAL_HOME="$t" NEXTCAL_NOW=2026-12-01T09:00:00+07:00 NEXTCAL_FAKE_HTTP_STATUS=$s env -u NEXTCAL_ICS_FILE "$BIN" --menu
    rm -rf "$t"
  done
}
check menu-signed-out       signed_out
if [ "$(grep -c 'Sign In Again…' Tests/expected/menu-signed-out.txt)" = 2 ]; then echo "ok       signed-out-has-sign-in-item"; else echo "FAILED   signed-out-has-sign-in-item"; fail=1; fi

# CJK and Hebrew titles: the bar text is cut by width (140 pt), the title is isolated, the spoken label has the whole title
long_titles() {
  for t in 09:00 10:20; do
    echo "== $t"; NEXTCAL_ICS_FILE="$PWD/Tests/fixtures/long-titles.ics" at "2026-12-01T$t:00+07:00" "$BIN" --menu
  done
}
check menu-long-titles      long_titles

# the menu code never says "Google Calendar" (the count is 0)
if [ "$(grep -c "Google Calendar" Sources/CalendarDesk/MenuBar.swift || true)" = 0 ]; then echo "ok       menu-code-no-google-calendar"; else echo "FAILED   menu-code-no-google-calendar"; fail=1; fi
