#!/bin/bash
# For developers: removes Calendar Desk.app from ~/Applications (the "Uninstall Calendar Desk…" button on the Settings & About page does the same for
# users). The Calendar app (Google Calendar) is left alone.
#   scripts/uninstall.sh            remove the app
#   scripts/uninstall.sh --purge    also delete the settings folder (~/.config/manly-calendar)
set -euo pipefail
DEST="${NEXTCAL_APPS_DIR:-$HOME/Applications}"
# Only the new names are touched: an early-build app (or its settings) that is still installed is left alone.
rm -rf "$DEST/Calendar Desk.app"
if [ "${1:-}" = "--purge" ]; then rm -rf "$HOME/.config/manly-calendar"; echo "Removed settings in ~/.config/manly-calendar"; fi
echo "Uninstalled. To remove the Calendar app too:  firefoxpwa site uninstall <id>   (see: firefoxpwa site list)"
