# T6: the Welcome window. Sourced by Tests/run.sh; only calls check.

# the button comes before the tiles in the layout and in the text of the install stage
t6_order() {
  local t; t=$(NEXTCAL_FAKE_FREE_SPACE=ok NEXTCAL_FAKE_DEPS=missing "$BIN" --first-run-text | sed -n '/^-- install$/,/^-- installFailed$/p')
  local b; b=$(printf '%s\n' "$t" | grep -n 'button: Install in Terminal' | head -1 | cut -d: -f1)
  local f; f=$(printf '%s\n' "$t" | grep -n '   tile:' | head -1 | cut -d: -f1)
  if [ -n "$b" ] && [ -n "$f" ] && [ "$b" -lt "$f" ]; then echo "button line before the first tile line: yes"; else echo "button line before the first tile line: NO"; fi
  printf '%s\n' "$t" | grep -c 'tile:' | sed 's/^/tiles: /'
}
check t6-button-before-tiles t6_order

# the budgets (install 45, sign-in stages 32) and the stack order
t6_budget() {
  NEXTCAL_FAKE_FREE_SPACE=ok NEXTCAL_FAKE_DEPS=ready "$BIN" --first-run-text | grep -E 'ORDER|BUDGET signIn ≤ 32'
  NEXTCAL_FAKE_FREE_SPACE=ok NEXTCAL_FAKE_DEPS=missing "$BIN" --first-run-text | grep -E 'BUDGET install ≤ 45'
}
check t6-budget-and-order t6_budget
if grep -q 'ORDER: icon title line primary note tiles small made' Tests/expected/first-run-text.txt && grep -q 'BUDGET signIn ≤ 32' Tests/expected/first-run-text.txt; then echo "ok       t6-golden-has-order-and-budget"; else echo "FAILED   t6-golden-has-order-and-budget"; fail=1; fi

# the button: 260 wide, above the tiles, accent bezel, focus ring on
check welcome-frames "$BIN" --welcome-frames

# no stage clips with 1, 2 and 4 tiles
t6_clipping() {
  for d in "missing:runtime" "missing:firefoxpwa,runtime" "missing:brew,clt,firefoxpwa,runtime"; do
    echo "== $d"; NEXTCAL_FAKE_FREE_SPACE=ok NEXTCAL_FAKE_DEPS=$d "$BIN" --clipping | grep -c CLIPPED || true
  done
}
check t6-clipping-1-2-4-tiles t6_clipping

# the menu before the set-up is done: title "Set up", first item "Set Up Calendar Desk…"
not_set_up() {
  local t; t=$(mktemp -d)
  NEXTCAL_HOME="$t" NEXTCAL_FAKE_SETUP=pending NEXTCAL_NOW=2026-12-01T09:00:00+07:00 env -u NEXTCAL_ICS_FILE "$BIN" --menu
  rm -rf "$t"
}
check menu-not-set-up not_set_up
