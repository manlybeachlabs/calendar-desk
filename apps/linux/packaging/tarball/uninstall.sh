#!/bin/sh
# Removes Calendar Desk installed by install.sh: your settings, open-at-login entry and Calendar window first, then the installed files.
# Firefox PWA and its Firefox engine stay (other apps may use them).
set -eu
lib=$(cd "$(dirname "$0")" && pwd); prefix=$(cd "$lib/../.." && pwd); list="$lib/files.txt"
[ -f "$list" ] || { echo "no $list: was Calendar Desk installed with install.sh here?" >&2; exit 1; }
pkill -x calendar-desk >/dev/null 2>&1 || true
[ -x "$prefix/bin/calendar-desk" ] && "$prefix/bin/calendar-desk" --uninstall-user-data >/dev/null 2>&1 || true
while IFS= read -r f; do rm -f "$f"; done < "$list"
rm -f "$list"; rmdir "$lib" 2>/dev/null || true
find "$prefix/share/icons/hicolor" "$prefix/share/doc/calendar-desk" -type d -empty -delete 2>/dev/null || true
command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -q -t -f "$prefix/share/icons/hicolor" 2>/dev/null || true
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database -q "$prefix/share/applications" 2>/dev/null || true
echo "Calendar Desk is removed from $prefix."
