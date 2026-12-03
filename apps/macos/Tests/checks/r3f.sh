# Checks for the last fix pass. Sourced by Tests/run.sh; only calls check.

# a copy started from the disk image is taken over by the one from Applications (never the other way round)
r3f_handover() { "$BIN" --r3f-lines | grep '^handover'; }
check r3f-launch-handover r3f_handover

# after Sign In Again…, a live read that works counts as signed in even when Google kept the same cookie
r3f_same_cookie() { "$BIN" --r3f-lines | grep '^sign-in'; }
check r3f-sign-in-same-cookie r3f_same_cookie

# at Apple's step the button brings Apple's window forward
r3f_apple_button() { "$BIN" --r3f-lines | grep '^button'; }
check r3f-apple-button r3f_apple_button

# the address-route leftovers are gone; the removal link opens at the Uninstall section
r3f_cleanup() {
  grep -c 'isAcceptableICSAddress\|connectAddress' Sources/CalendarDesk/*.swift | grep -v ':0' | sed 's/^/leftover: /' || true
  grep -o 'install.md#uninstall' Sources/CalendarDesk/DockIcon.swift | head -1
  grep -o '"[0-9]* more meetings\|more meetings \\(i == 0' Sources/CalendarDesk/MenuBar.swift | head -1
}
check r3f-cleanup r3f_cleanup
