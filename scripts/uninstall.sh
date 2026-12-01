#!/bin/bash
# Removes NextCal.app, its launch agents and (with --purge) its settings. The Calendar app itself is left alone.
set -euo pipefail
for label in app.nextcal.menubar app.nextcal.date-icon; do
  launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
  rm -f "$HOME/Library/LaunchAgents/$label.plist"
done
rm -rf "$HOME/Applications/NextCal.app" "$HOME/.local/share/nextcal"
if [ "${1:-}" = "--purge" ]; then rm -rf "$HOME/.config/nextcal"; echo "Removed settings in ~/.config/nextcal"; fi
echo "Uninstalled. To remove the Calendar app too:  firefoxpwa site uninstall <id>   (see: firefoxpwa site list)"
