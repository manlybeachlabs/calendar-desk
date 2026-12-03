# R2-F1: Welcome and onboarding. Sourced by Tests/run.sh; only calls check.

# A2-01: Sign In Again… always opens the sign-in, even when an old cookie is still on disk; an old cookie is not a new sign-in
r2f1_sign_in_again() {
  "$BIN" --welcome-transitions | grep -E 'sign-in-again|after sign-in-again|signed in, normal open'
  grep -c 'func signInAgain() { FirstRunWindow.show(forceSignIn: true)' Sources/CalendarDesk/MenuBar.swift | sed 's/^/the menu item forces the sign-in: /'
}
check r2f1-sign-in-again r2f1_sign_in_again

# A2-03: every reason the script can write has its own line, and every failure carries the Terminal note
r2f1_failures() {
  NEXTCAL_FAKE_FREE_SPACE=ok NEXTCAL_FAKE_DEPS=missing "$BIN" --first-run-text | sed -n '/^-- installFailed$/,/^-- lowSpace$/p' | grep -E 'reason |note:'
}
check r2f1-failure-lines r2f1_failures

# A2-06: from the disk image the Welcome line says to drag first, and there is no button
r2f1_move_first() {
  NEXTCAL_FAKE_FREE_SPACE=ok NEXTCAL_FAKE_DEPS=missing "$BIN" --first-run-text | sed -n '/^-- moveFirst$/,/visible words/p'
  "$BIN" --welcome-transitions | grep -E 'disk image|^runs from'
}
check r2f1-move-first r2f1_move_first

# A2-07: the Terminal steps are numbered from what is missing; skipped steps have no number and use the tile's name
r2f1_script_steps() {
  for d in missing:firefoxpwa,runtime missing:runtime missing; do
    echo "== $d"; NEXTCAL_FAKE_FREE_SPACE=ok NEXTCAL_FAKE_DEPS=$d "$BIN" --print-install-script | grep -E "^  *echo '(Step|[A-Z][A-Za-z ]+: already)" | sed 's/^ *//'
  done
}
check r2f1-script-steps r2f1_script_steps

# A2-08: at Apple's step the note says where to click
r2f1_apple_note() { "$BIN" --welcome-transitions | grep -E 'waiting, marker clt'; }
check r2f1-apple-step-note r2f1_apple_note

# A2-12: a returning person is not called a newcomer
r2f1_returning() { NEXTCAL_FAKE_FREE_SPACE=ok NEXTCAL_FAKE_DEPS=ready "$BIN" --first-run-text | grep 'line when returning'; }
check r2f1-returning-line r2f1_returning

# A2-09, A2-11 = B2-16: the disabled button keeps its colour (paler); no tile wears the button's purple
r2f1_looks() {
  grep -c 'disabledControlTextColor' Sources/CalendarDesk/SettingsWindow.swift | sed 's/^/disabled button uses the grey text colour as its fill: /'
  grep -E 'case \.runtime: return NSColor' Sources/CalendarDesk/Requirements.swift | sed -E 's/^ *//; s/ *\/\/.*//'
}
check r2f1-button-and-tile-colours r2f1_looks
