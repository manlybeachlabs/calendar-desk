#!/bin/bash
# For developers: builds Manly Calendar.app from this checkout and copies it into ~/Applications.
# (Users download the DMG from GitHub Releases instead; see docs/install.md.)
#   scripts/install.sh              build for this Mac's chip, copy, open
#   scripts/install.sh --no-open    build and copy only
# Open at Login is switched on inside the app (Settings & About), not here.
set -euo pipefail
cd "$(dirname "$0")/.."

DEST="${NEXTCAL_APPS_DIR:-$HOME/Applications}"
scripts/build-release.sh --app-only --native
mkdir -p "$DEST"
rm -rf "$DEST/Manly Calendar.app"
cp -R "dist/Manly Calendar.app" "$DEST/Manly Calendar.app"
echo "Installed $DEST/Manly Calendar.app"
if [ "${1:-}" != "--no-open" ]; then open "$DEST/Manly Calendar.app"; fi
