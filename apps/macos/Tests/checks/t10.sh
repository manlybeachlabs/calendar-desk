# T10: one app at the edges (one Quit, the small menu of Settings and Welcome, login starts both parts, the login approval note)
# the quit asks the window app to quit, then the menu bar part itself; the window app's quit asks the menu bar part (hook-menus, node)
quit_both() {
  grep -A4 'func quitAll' Sources/CalendarDesk/MenuBar.swift | grep -c 'quitCalendarWindowApp()' | sed 's/^ *//; s/^/dropdown Quit terminates the window app first: /'
  grep -A4 'func quitAll' Sources/CalendarDesk/MenuBar.swift | grep -c 'NSApp.terminate(nil)' | sed 's/^ *//; s/^/menu bar part terminates itself: /'
  echo "window app Quit runs: $("$BIN" --dock-hook-script | grep -o '"-g", "-n", "-b", BUNDLE_ID, "--args", "--quit"')"
  "$BIN" --dock-hook-script | grep -c '"quit-application-granted"' | sed 's/^ *//; s/^/the boot script watches quit-application-granted: /'
  grep -c 'func applicationWillTerminate.*gateCleanup()' Sources/CalendarDesk/MenuBar.swift | sed 's/^ *//; s/^/quit deletes the gate file: /'
}
check quit-cleanup-call     quit_both
# --quit quits the running copy and shows nothing: with no other copy it exits 0 at once
if "$BIN" --quit; then echo "ok       t10-quit-flag-exits-at-once"; else echo "FAILED   t10-quit-flag-exits-at-once"; fail=1; fi
# the small menu while Settings or Welcome is key
check t10-minimal-menu "$BIN" --minimal-menu
# the login checkbox is never mixed; the note names the pane per macOS version
check login-approval-text "$BIN" --login-approval-text
if grep -q '\.mixed' Sources/CalendarDesk/SettingsWindow.swift; then echo "FAILED   t10-login-box-never-mixed"; fail=1; else echo "ok       t10-login-box-never-mixed"; fi
if grep -q 'Set up Google Calendar…)' Sources/CalendarDesk/main.swift; then echo "FAILED   t10-main-text-names-calendar-desk"; fail=1; else echo "ok       t10-main-text-names-calendar-desk"; fi
