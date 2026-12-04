# R2-F2: the menu bar item and its menu. Sourced by Tests/run.sh; only calls check.

# C2-01: on a short screen the event list gives way; the foot (Join ... Quit) and the three Manly Beach Labs rows never do.
# 50 meetings on 1 Dec and 20 on 2 Dec (the 50-event fixture shape), a 765 pt screen (1280x800 minus the menu bar), and a tall one.
r2f2_busy_ics() {
  local f="$SCRATCH/r2f2-busy.ics" n d m
  { echo "BEGIN:VCALENDAR"; echo "VERSION:2.0"
    for n in $(seq 1 70); do
      if [ "$n" -le 50 ]; then d=20261201; m=$(( (n - 1) * 5 + 540 )); else d=20261202; m=$(( (n - 51) * 5 + 540 )); fi
      printf 'BEGIN:VEVENT\nUID:busy%s@test\nDTSTART;TZID=Asia/Ho_Chi_Minh:%sT%02d%02d00\nDTEND;TZID=Asia/Ho_Chi_Minh:%sT%02d%02d00\nSUMMARY:Event %02d\n' "$n" "$d" $((m / 60)) $((m % 60)) "$d" $(((m + 5) / 60)) $(((m + 5) % 60)) "$n"
      [ $((n % 3)) = 0 ] && printf 'DESCRIPTION:https://zoom.us/j/%s https://example.com/a%s https://example.com/b%s\n' "$n" "$n" "$n"
      echo "END:VEVENT"
    done; echo "END:VCALENDAR"; } > "$f"
  echo "$f"
}
r2f2_short_screen() {
  local f out; f=$(r2f2_busy_ics)
  out=$(NEXTCAL_ICS_FILE="$f" NEXTCAL_SCREEN_HEIGHT=765 at 2026-12-01T08:00:00+07:00 "$BIN" --menu)
  echo "$out" | grep -vE '^SPOKEN' | tail -n 16
  echo "ends with Quit: $([[ "$(echo "$out" | grep -v '^SPOKEN' | tail -n 1)" == *'Quit Calendar Desk'* ]] && echo yes || echo NO)"
  echo "the three Manly Beach Labs rows: $(echo "$out" | grep -cE 'Visit Manly Beach Labs|Follow Manly Beach Labs on X|View Calendar Desk on GitHub')"
  echo "rows cut: $(echo "$out" | grep -E '^  [0-9]+ more meetings (today|tomorrow)$' | tr '\n' '|')"
  echo "menu lines on the short screen: $(echo "$out" | wc -l | tr -d ' '); on a tall screen: $(NEXTCAL_ICS_FILE="$f" NEXTCAL_SCREEN_HEIGHT=5000 at 2026-12-01T08:00:00+07:00 "$BIN" --menu | wc -l | tr -d ' ')"
  echo "the first meeting keeps its place: $(echo "$out" | grep -m1 '^  [0-9].*Event 01')"
}
check r2f2-short-screen     r2f2_short_screen
if [ "$(r2f2_short_screen | grep -c 'ends with Quit: yes')" = 1 ]; then echo "ok       r2f2-short-screen-ends-with-quit"; else echo "FAILED   r2f2-short-screen-ends-with-quit"; fail=1; fi
if [ "$(r2f2_short_screen | grep -c 'rows cut: *[0-9]* more')" = 1 ]; then echo "ok       r2f2-short-screen-cuts-the-list"; else echo "FAILED   r2f2-short-screen-cuts-the-list"; fail=1; fi
# The sample day on 1280x800 (765 pt). Changed 4 Dec 2026 (owner's decision, release 0.3.1): it said "the sample day fits whole", true
# with macOS 15's 21 pt rows; macOS 27's rows are 24 pt, the real menu was 839 pt and its last rows (Quit) ran past the screen. Now: with
# the row heights of macOS 27 (24 pt), the menu at 765 pt never runs past the screen; meetings beyond the budget go to the overflow row.
r2f2_sample_fits() {
  local out planned budget
  out=$(NEXTCAL_MENU_ROWS=24,28,22,8 NEXTCAL_MENU_FIT=1 NEXTCAL_SCREEN_HEIGHT=765 at 2026-12-01T09:00:00+07:00 "$BIN" --menu)
  planned=$(echo "$out" | sed -n 's/^FIT: planned \([0-9]*\) pt, budget \([0-9]*\) pt.*/\1/p'); budget=$(echo "$out" | sed -n 's/^FIT: planned [0-9]* pt, budget \([0-9]*\) pt.*/\1/p')
  echo "$out" | grep '^FIT:'
  echo "fits the screen: $([ -n "$planned" ] && [ "$planned" -le "$budget" ] && echo yes || echo NO)"
  echo "ends with Quit: $([[ "$(echo "$out" | grep -vE '^(SPOKEN|FIT)' | tail -n 1)" == *'Quit Calendar Desk'* ]] && echo yes || echo NO)"
  echo "overflow rows: $(echo "$out" | grep -E '^ +(\+[0-9]+ more|[0-9]+ more meetings (today|tomorrow))$' | sed 's/^ *//' | tr '\n' '|')"
}
check r2f2-sample-fits-765  r2f2_sample_fits

# C2-02, C2-15: a status line that has a way out has the item for it right under it; one name for the address; C2-07: live says nothing about its source
r2f2_status_actions() {
  local t
  t=$(mktemp -d); printf 'off\n' > "$t/live-updates"
  echo "== live updates off, no private address"
  NEXTCAL_HOME="$t" NEXTCAL_NOW=2026-12-01T09:00:00+07:00 env -u NEXTCAL_ICS_FILE "$BIN" --menu | sed -n '1,5p'
  rm -rf "$t"; t=$(mktemp -d)
  echo "== live updates on, no Calendar window profile, no private address"
  NEXTCAL_HOME="$t" NEXTCAL_PWA_DIR=/nonexistent-manly-calendar-test/firefoxpwa NEXTCAL_NOW=2026-12-01T09:00:00+07:00 env -u NEXTCAL_ICS_FILE "$BIN" --menu | sed -n '1,5p'
  rm -rf "$t"; t=$(mktemp -d)
  echo "== live source: the Updated line has no source words"
  NEXTCAL_HOME="$t" NEXTCAL_NOW=2026-12-01T09:00:00+07:00 NEXTCAL_FAKE_HTTP_STATUS=200 env -u NEXTCAL_ICS_FILE "$BIN" --menu | grep 'Updated'
  rm -rf "$t"
  echo "== private address source keeps its words"
  at 2026-12-01T09:00:00+07:00 "$BIN" --menu | grep 'Updated'
}
check r2f2-status-actions   r2f2_status_actions

# C2-08, C2-13, C2-14, B2-08, B2-15: the picture-level parts (images, views, the glyph) are checked in the code and in the menu text
r2f2_code() {
  local m=Sources/CalendarDesk/MenuBar.swift r=Sources/CalendarDesk/RowViews.swift
  echo "Quit has a symbol: $(grep -q 'quit.image = symbol' $m && echo yes || echo NO)"
  echo "Join has a symbol: $(grep -q 'j.image = symbol' $m && echo yes || echo NO)"
  echo "day headers are views (DayHeaderView): $(grep -q 'DayHeaderView(' $m && grep -q 'class DayHeaderView' $r && echo yes || echo NO)"
  echo "no plain disabled header item: $(grep -q 'head.attributedTitle' $m && echo NO || echo yes)"
  echo "+N more not in tertiary grey: $(grep -q 'tertiaryLabelColor' $m && echo NO || echo yes)"
  echo "straight quotes in a Join title: $(grep -c 'title: "Join \\"' $m)"
  echo "the bar item is the drawn brand mark, a template image: $(grep -q 'func brandBarImage' $m && grep -q 'img.isTemplate = true' $m && echo yes || echo NO)"
  echo "the bar never asks SF Symbols for the default glyph: $(grep -q 'systemSymbolName: defaultSymbol' $m && echo NO || echo yes)"
  echo "idle symbols stay: $(grep -c 'beach.umbrella.fill\|moon.stars.fill' $m)"
  echo "X row symbol is not the e-mail @: $(grep -q '"at"' $m && echo NO || echo yes)"
}
check r2f2-code             r2f2_code
