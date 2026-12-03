# Update settings coverage. Sourced by Tests/run.sh; only defines functions and calls check.

# one section of a table mode's output ("== name" up to the next "== ")
cov_section() { "$BIN" "$1" | awk -v s="== $2" '/^== /{p=($0==s); next} p'; }

upd_can_run()  { cov_section --update-settings-table "can run"; }
upd_agent()    { cov_section --update-settings-table "user agent"; }
upd_env()      { cov_section --update-settings-table "test environment"; }
check upd-01-can-run          upd_can_run          # only a feed plus a real key can run; a placeholder (even with spaces/newline) never
check upd-06-user-agent       upd_agent            # the app and its version, nothing else
check upd-08-test-environment upd_env              # only NEXTCAL_ keys, never for the release id, a caller's value wins

# the public key file: a placeholder key almost shipped once; this fails if the file goes back to it
upd_public_key() {
  local f=assets/sparkle-public-key.txt key n
  key=$(grep -v '^#' "$f" | tr -d '[:space:]')
  n=$(printf '%s' "$key" | base64 -D 2>/dev/null | wc -c | tr -d ' ')
  echo "key is base64 of 32 bytes: $([ "$n" = 32 ] && echo yes || echo NO)"
  echo "key is the placeholder (43 A's and =): $([ "$key" = "$(printf 'A%.0s' $(seq 1 43))=" ] && echo YES || echo no)"
  echo "key appears once in the file: $([ "$(grep -v '^#' "$f" | grep -c '[^[:space:]]')" = 1 ] && echo yes || echo NO)"
}
check upd-02-public-key upd_public_key

# what the release script writes into Info.plist for updates
upd_release_plist() {
  grep -o 'Add :SU[A-Za-z]* [a-z]* [^"]*' scripts/build-release.sh | sed -E 's/^Add :(SU[A-Za-z]*) ([a-z]+) /\1 \2 /' | sort
  local url; url=$(sed -n 's/^ *static let releaseURL = "\(.*\)"$/\1/p' Sources/CalendarDesk/Updates.swift)
  echo "feed address is UpdateFeed.releaseURL: $([ -n "$url" ] && grep -q 'releaseURL = "\\(.*\\)"' scripts/build-release.sh && grep -q 'Add :SUFeedURL string $FEED_URL' scripts/build-release.sh && echo yes || echo NO)"
}
check upd-03-release-plist upd_release_plist
