#!/bin/bash
# Doc-strings gate: the docs may quote only menu items, buttons and window lines that exist in the app.
# Looked at in README.md, CHANGELOG.md and docs/{install,troubleshooting,how-it-works,privacy,messaging,marketing}.md:
#   - a **bold** name that ends with "…", or that starts like a button or menu item the app has (Turn On, Refresh, Quit, Open Calendar Desk,
#     View, Visit, Follow, Join, Show, Install in, Sign In, Done), and
#   - a "double-quoted" line of 4 or more words that ends with . ! ? or … (a line the app shows).
# Each must appear in Strings.swift, MenuBar.swift, FirstRunWindow.swift, SettingsWindow.swift, Requirements.swift or Tests/expected/hook-menus.txt
# (straight and curly apostrophes count the same).
# Words from macOS, Terminal or other tools go in scripts/doc-strings-allow.txt (one per line, with the reason in a comment line above).
# Prints one line per offender and exits 1 when there is any; prints nothing and exits 0 otherwise.
cd "$(dirname "$0")/.." || exit 2
DOCS=(README.md docs/install.md docs/troubleshooting.md docs/how-it-works.md docs/privacy.md docs/messaging.md docs/marketing.md CHANGELOG.md)
SRC=(Sources/CalendarDesk/Strings.swift Sources/CalendarDesk/MenuBar.swift Tests/expected/hook-menus.txt Sources/CalendarDesk/FirstRunWindow.swift Sources/CalendarDesk/SettingsWindow.swift Sources/CalendarDesk/Requirements.swift Sources/CalendarDesk/CalendarsSection.swift)
norm() { sed "s/[’‘]/'/g"; }
# Swift comments do not count (a trailing "// ..." is cut off): only what the app really shows.
corpus=$( { sed -E 's#[[:space:]]+//.*$##; /^[[:space:]]*\/\//d' "${SRC[0]}" "${SRC[1]}" "${SRC[3]}" "${SRC[4]}" "${SRC[5]}" "${SRC[6]}"; cat "${SRC[2]}"; } | norm)
allow=$(grep -v '^#' scripts/doc-strings-allow.txt 2>/dev/null | norm)
bad=0
check_one() {   # file, kind, text
  local t; t=$(printf '%s' "$3" | norm)
  printf '%s\n' "$allow" | grep -qxF -- "$t" && return
  if printf '%s\n' "$corpus" | grep -qF -- "$t"; then return; fi
  echo "$1: $2 not in the app: $3"; bad=1
}
for f in "${DOCS[@]}"; do
  [ -f "$f" ] || continue
  awk '/^```/ {c = !c; next} !c {print}' "$f" > /tmp/doc-strings.$$
  while IFS= read -r s; do check_one "$f" "menu item" "$s"; done < <({ grep -o '\*\*[^*]*…\*\*' /tmp/doc-strings.$$; grep -oE '\*\*(Turn On|Refresh|Quit |Open Calendar Desk|View |Visit |Follow |Join|Show |Install in|Sign In|Done)[^*]*\*\*' /tmp/doc-strings.$$; } | sed 's/^\*\*//;s/\*\*$//' | sort -u)
  while IFS= read -r s; do
    [ "$(printf '%s' "$s" | wc -w)" -ge 4 ] && check_one "$f" "line" "$s"
  done < <(sed 's/[“”]/"/g' /tmp/doc-strings.$$ | grep -o '"[A-Z][^"]*[.!?…]"' | sed 's/^"//;s/"$//' | sort -u)
done
rm -f /tmp/doc-strings.$$
exit $bad
