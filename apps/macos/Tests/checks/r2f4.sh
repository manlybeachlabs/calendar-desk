# R2-F4: docs truth and cleanup. Sourced by Tests/run.sh; only calls check.
r2f4_count() {   # label, pattern, files...: how many lines match (0 is the goal for a retired wording)
  local label=$1 pat=$2; shift 2
  printf '%s: %s\n' "$label" "$(cat "$@" | grep -c -e "$pat" || true)"
}
r2f4_doc_strings() {
  echo "doc strings not in the app: $("$ROOT/scripts/doc-strings.sh" | wc -l | tr -d ' ')"
  "$ROOT/scripts/doc-strings.sh" || true
}
r2f4_stale_words() {
  local readme=$ROOT/README.md t=$ROOT/docs/troubleshooting.md h=$ROOT/docs/how-it-works.md i=$ROOT/docs/install.md p=$ROOT/docs/privacy.md
  r2f4_count "README old bar format (· 12m)" 'Planning review · 12m' $readme
  r2f4_count "README Open Google Calendar" 'Open Google Calendar' $readme
  r2f4_count "README says Calendar Desk is Google Calendar" 'Calendar Desk is Google Calendar as a Mac app' $readme
  r2f4_count "README falls back to the private iCal address" 'falls back to the private iCal address' $readme
  r2f4_count "README menu bar menu named among the brand links" 'Settings & More page, welcome window)' $readme
  r2f4_count "uninstall steps ask for the Google Calendar one" 'the Google Calendar one' $readme $i
  r2f4_count "private iCal address offered as an alternative" 'alternative Google offers' $i $h
  r2f4_count "privacy: address if you set one" 'if you set one' $p
  r2f4_count "troubleshooting: Calendar Desk Settings…" 'Calendar Desk Settings…' $t $h $p
  r2f4_count "troubleshooting: Browser Settings (advanced)…" '[^d] Browser Settings (advanced)…\|Tools, Browser Settings (advanced)…' $t $h
  r2f4_count "troubleshooting: Press Install in Terminal to try again" 'Press Install in Terminal to try again' $t
  r2f4_count "troubleshooting: Quit Firefox question still described" 'Quit Firefox or close current tab' $t
  r2f4_count "how-it-works: Enjoy! and 3 seconds" 'Enjoy!\|closes after 3 seconds' $h
  r2f4_count "how-it-works: old word budget" '20 in the others' $h
  r2f4_count "how-it-works: Add an address" 'Add an address' $h
}
r2f4_install_order() {
  # the macOS first-open warning is linked from the install steps, before the install script section
  local link script
  link=$(grep -n 'first-time-you-open-it' "$ROOT/docs/install.md" | head -1 | cut -d: -f1)
  script=$(grep -n '^## What the install script does' "$ROOT/docs/install.md" | head -1 | cut -d: -f1)
  [ -n "$link" ] && [ -n "$script" ] && [ "$link" -lt "$script" ] && echo "install.md steps link the first-open warning: yes" || echo "install.md steps link the first-open warning: NO"
  local sec; sec=$(grep -n '^## First time you open it' "$ROOT/docs/install.md" | head -1 | cut -d: -f1)
  [ -n "$sec" ] && [ -n "$script" ] && [ "$sec" -lt "$script" ] && echo "first-open section before the install script: yes" || echo "first-open section before the install script: NO"
  grep -q 'then enter your Mac password' "$ROOT/README.md" && echo "README step names the password prompt: yes" || echo "README step names the password prompt: NO"
  grep -q 'named \*\*Calendar Desk\*\*' "$ROOT/docs/install.md" && echo "install.md names the site Calendar Desk: yes" || echo "install.md names the site Calendar Desk: NO"
}
r2f4_cleanup() {
  [ -e Sources/CalendarDesk/Uninstall.swift ] && echo "Uninstall.swift: still there" || echo "Uninstall.swift: gone"
  r2f4_count "uninstall modes in main.swift" 'uninstall' Sources/CalendarDesk/main.swift
  for g in uninstall-plan uninstall-keeps-early-folder t3-destructive-button t3-no-calendar-app t3-window-command; do
    [ -e "$EXPECTED/$g.txt" ] && echo "golden $g: still there" || echo "golden $g: gone"
  done
  r2f4_count "uninstall mentions in README and how-it-works modes" '\-\-uninstall' "$ROOT/README.md" "$ROOT/docs/how-it-works.md"
  r2f4_count "check-repo allows ai-limiter" 'ai-limiter' "$ROOT/scripts/check-repo.sh"
  r2f4_count "stale 'Uninstall link' comments in SettingsWindow" 'a new address' Sources/CalendarDesk/SettingsWindow.swift
  [ -e scripts/uninstall.sh ] && echo "scripts/uninstall.sh (undocumented, named a button that is gone): still there" || echo "scripts/uninstall.sh (undocumented, named a button that is gone): gone"
}
r2f4_settings() {
  grep -q 'bottom: 24, right: 28' Sources/CalendarDesk/SettingsWindow.swift && echo "Settings bottom inset 24: yes" || echo "Settings bottom inset 24: NO"
  grep -q 'moreTools = "More free apps for your Mac."' Sources/CalendarDesk/Strings.swift && echo "Settings line: More free apps for your Mac.: yes" || echo "Settings line: More free apps for your Mac.: NO"
  grep -q 'content: "whats_new"' Sources/CalendarDesk/Links+Brand.swift && echo "What's new has its own tag: yes" || echo "What's new has its own tag: NO"
  grep -q 'whats_new' "$ROOT/docs/marketing.md" && echo "marketing.md lists the What's new link: yes" || echo "marketing.md lists the What's new link: NO"
  grep -q 'whats_new' "$ROOT/scripts/check-repo.sh" && echo "check-repo knows the whats_new tag: yes" || echo "check-repo knows the whats_new tag: NO"
}
check r2f4-doc-strings   r2f4_doc_strings
check r2f4-stale-words   r2f4_stale_words
check r2f4-install-order r2f4_install_order
check r2f4-cleanup       r2f4_cleanup
check r2f4-settings      r2f4_settings
