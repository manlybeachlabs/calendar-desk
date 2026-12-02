#!/bin/bash
# Doc-strings gate: the docs may quote only menu items, buttons and window lines that exist in the app.
# Looked at in README.md and docs/{install,troubleshooting,how-it-works,privacy,messaging}.md:
#   - a **bold** name that ends with "…" (a menu item or button), and
#   - a "double-quoted" line of 4 or more words that ends with . ! ? or … (a line the app shows).
# Each must appear in Sources/CalendarDesk/Strings.swift, MenuBar.swift or Tests/expected/hook-menus.txt
# (straight and curly apostrophes count the same).
# Words from macOS, Terminal or other tools go in scripts/doc-strings-allow.txt (one per line, with the reason in a comment line above).
# Prints one line per offender and exits 1 when there is any; prints nothing and exits 0 otherwise.
cd "$(dirname "$0")/.." || exit 2
DOCS=(README.md docs/install.md docs/troubleshooting.md docs/how-it-works.md docs/privacy.md docs/messaging.md)
SRC=(Sources/CalendarDesk/Strings.swift Sources/CalendarDesk/MenuBar.swift Tests/expected/hook-menus.txt)
norm() { sed "s/[’‘]/'/g"; }
# Swift comments do not count (a trailing "// ..." is cut off): only what the app really shows.
corpus=$( { sed -E 's#[[:space:]]+//.*$##; /^[[:space:]]*\/\//d' "${SRC[0]}" "${SRC[1]}"; cat "${SRC[2]}"; } | norm)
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
  while IFS= read -r s; do check_one "$f" "menu item" "$s"; done < <(grep -o '\*\*[^*]*…\*\*' /tmp/doc-strings.$$ | sed 's/^\*\*//;s/\*\*$//' | sort -u)
  while IFS= read -r s; do
    [ "$(printf '%s' "$s" | wc -w)" -ge 4 ] && check_one "$f" "line" "$s"
  done < <(grep -o '"[A-Z][^"]*[.!?…]"' /tmp/doc-strings.$$ | sed 's/^"//;s/"$//' | sort -u)
done
rm -f /tmp/doc-strings.$$
exit $bad
