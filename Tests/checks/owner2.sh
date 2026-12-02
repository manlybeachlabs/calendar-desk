# The owner's second round of tests (2 Dec): Settings from the Calendar window, the browser's search and downloads keys,
# Google's signed-out sales page, the Dock icon kept, the first-run notices off. Sourced by Tests/run.sh; only calls check.
owner2_hook() {
  local s; s=$("$BIN" --dock-hook-script)
  printf '%s' "$s" | grep -q '"-n", "-b", BUNDLE_ID, "--args", "--show-settings"' && echo "Settings & More from the window starts a new copy (-n): yes" || echo "Settings & More from the window starts a new copy (-n): NO"
  for l in search-focus-shortcut search-focus-shortcut-alt downloads-shortcut; do
    printf '%s' "$s" | grep -q "l === \"$l\"" && echo "key $l off: yes" || echo "key $l off: NO"
  done
  printf '%s' "$s" | grep -q 'k.id === "key_openDownloads"' && echo "key key_openDownloads (⌘J) off: yes" || echo "key key_openDownloads (⌘J) off: NO"
  printf '%s' "$s" | grep -q 'String(current) !== String(ourImage)' && echo "Dock icon put back when replaced: yes" || echo "Dock icon put back when replaced: NO"
  printf '%s' "$s" | grep -q 'tab.setAttribute("calendar-desk", "true")' && echo "a calendar tab is marked for Calendar Desk's icon: yes" || echo "a calendar tab is marked for Calendar Desk's icon: NO"
  printf '%s' "$s" | grep -q 'tab.setAttribute("image", tabIcon)' && echo "a calendar tab gets Calendar Desk's icon from the script: yes" || echo "a calendar tab gets Calendar Desk's icon from the script: NO"
  printf '%s' "$s" | grep -q 'workspace.google.com' && echo "sales page goes to sign-in: yes" || echo "sales page goes to sign-in: NO"
}
check owner2-hook owner2_hook
owner2_prefs() { setup_dry_run | grep -oE 'user_pref\("(datareporting|browser\.shell|browser\.aboutwelcome|trailhead)[^)]*\)' ; }
check owner2-first-run-notices-off owner2_prefs
