#!/bin/sh
# Installs Calendar Desk from this folder: for you (~/.local, no root) or, with --system, for everyone (/usr/local, run with sudo).
#   ./install.sh [--system] [--prefix <dir>]
set -eu
src=$(cd "$(dirname "$0")" && pwd)
prefix="$HOME/.local"
while [ $# -gt 0 ]; do
  case "$1" in
    --system) prefix=/usr/local; shift ;;
    --prefix) prefix="$2"; shift 2 ;;
    -h|--help) sed -n '2,3p' "$0"; exit 0 ;;
    *) echo "unknown option $1" >&2; exit 2 ;;
  esac
done
lib="$prefix/lib/calendar-desk"; list="$lib/files.txt"
mkdir -p "$lib"; : > "$list.new"
put() {   # put <mode> <file in this folder> <installed path>
  mkdir -p "$(dirname "$2")" 2>/dev/null || true
  install -D -m "$1" "$src/$2" "$3"; echo "$3" >> "$list.new"
}
put 755 bin/calendar-desk "$prefix/bin/calendar-desk"
# the menu entry starts the installed program by its full path (~/.local/bin is not on every desktop's PATH)
mkdir -p "$prefix/share/applications"
sed "s|^Exec=calendar-desk|Exec=$prefix/bin/calendar-desk|" "$src/share/applications/com.manlybeachlabs.CalendarDesk.desktop" \
  > "$prefix/share/applications/com.manlybeachlabs.CalendarDesk.desktop"
echo "$prefix/share/applications/com.manlybeachlabs.CalendarDesk.desktop" >> "$list.new"
for f in $(cd "$src" && find share/icons share/doc -type f); do put 644 "$f" "$prefix/$f"; done
install -m755 "$src/uninstall.sh" "$lib/uninstall.sh"
echo "$lib/uninstall.sh" >> "$list.new"; mv "$list.new" "$list"
command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -q -t -f "$prefix/share/icons/hicolor" 2>/dev/null || true
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database -q "$prefix/share/applications" 2>/dev/null || true
echo "Calendar Desk is installed in $prefix."
missing=$(ldd "$prefix/bin/calendar-desk" 2>/dev/null | grep "not found" || true)
if v=$("$prefix/bin/calendar-desk" --version 2>/dev/null); then echo "$v"; else
  echo "It does not start yet: install GTK 4 (4.10 or later), libadwaita (1.4 or later) and ICU with your package manager." >&2
fi
[ -z "$missing" ] || { echo "Missing libraries:" >&2; echo "$missing" >&2; }
echo "Open it from your applications menu. To remove it: $lib/uninstall.sh"
