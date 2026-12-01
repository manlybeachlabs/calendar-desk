#!/bin/bash
# Turns calendar.google.com into its own Mac app: real Firefox engine (so Google sign-in just works),
# its own window, tabs, and a date icon. Safe to run again: it only re-applies the settings.
#   scripts/setup-calendar-app.sh [--name "Google Calendar"]
# Needs:  brew install firefoxpwa && firefoxpwa runtime install
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$HERE/lib.sh"

NAME="Google Calendar"
[ "${1:-}" = "--name" ] && [ -n "${2:-}" ] && NAME="$2"

command -v firefoxpwa >/dev/null || { echo "firefoxpwa is missing. Install it first:"; echo "  brew install firefoxpwa && firefoxpwa runtime install"; exit 1; }

existing="$(calendar_site || true)"
if [ -n "$existing" ]; then
  IFS='|' read -r SITE PROFILE NAME <<<"$existing"
  echo "The Calendar app already exists ($NAME). Re-applying its settings."
else
  # Its own profile: the shared "Default" profile of firefoxpwa is not initialised and fails with "Profile Missing".
  out="$(firefoxpwa profile create --name "$NAME" 2>&1)"
  PROFILE="$(sed -n 's/.*Profile created: //p' <<<"$out" | tail -1)"
  [ -n "$PROFILE" ] || { echo "Could not create the profile:"; echo "$out"; exit 1; }
  # calendar.google.com has no web app manifest, so hand firefoxpwa one (as a data: URL).
  manifest="{\"name\":\"$NAME\",\"short_name\":\"$NAME\",\"start_url\":\"https://calendar.google.com/calendar/u/0/r\",\"scope\":\"https://calendar.google.com/\",\"display\":\"standalone\"}"
  data_url="data:application/manifest+json;base64,$(printf '%s' "$manifest" | base64 | tr -d '\n')"
  out="$(firefoxpwa site install "$data_url" --document-url https://calendar.google.com/calendar/u/0/r --name "$NAME" --profile "$PROFILE" 2>&1)"
  SITE="$(sed -n 's/.*Web app installed: //p' <<<"$out" | tail -1)"
  [ -n "$SITE" ] || { echo "Could not install the app:"; echo "$out"; exit 1; }
  echo "Installed $NAME"
fi

# Settings of the app (read when it starts): tabs on, new tabs for links and for events opened from the menu bar.
PD="$HOME/Library/Application Support/firefoxpwa/profiles/$PROFILE"
mkdir -p "$PD"
set_pref() {
  touch "$PD/user.js"
  { grep -v "\"$1\"" "$PD/user.js" || true; echo "user_pref(\"$1\", $2);"; } > "$PD/user.js.tmp"
  mv "$PD/user.js.tmp" "$PD/user.js"
}
set_pref firefoxpwa.enableTabsMode true      # tab bar
set_pref firefoxpwa.linksTarget 3            # links open in a new tab
set_pref firefoxpwa.launchType 1             # opening a page from outside (menu bar) uses a new tab of the running window

# A profile is only complete after its first start.
if ! pgrep -f "firefox --class FFPWA-$SITE" >/dev/null; then
  (firefoxpwa site launch --direct-launch "$SITE" >/dev/null 2>&1 &)
  echo "Starting the app for the first time (about 15 seconds)..."
  sleep 15
fi

"$HERE/date-icon.sh"
echo
echo "Done. Sign in to Google in the \"$NAME\" window once."
echo "Optional: scripts/date-icon.sh --install keeps the icon on today's date."
