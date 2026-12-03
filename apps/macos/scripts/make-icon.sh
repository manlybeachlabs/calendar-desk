#!/bin/bash
# Renders assets/AppIcon.svg into assets/AppIcon.icns using only tools that ship with macOS (sips, iconutil).
#   scripts/make-icon.sh
set -euo pipefail
cd "$(dirname "$0")/.."

SRC=assets/AppIcon.svg
OUT=assets/AppIcon.icns
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT

BIG="$WORK/big.png"
sips -s format png "$SRC" --out "$BIG" >/dev/null 2>&1   # sips renders SVG with a transparent background
[ -f "$BIG" ] || { echo "Could not render $SRC (sips failed)."; exit 1; }

SET="$WORK/AppIcon.iconset"; mkdir "$SET"
for s in 16 32 128 256 512; do
  sips -z "$s" "$s" "$BIG" --out "$SET/icon_${s}x${s}.png" >/dev/null
  sips -z "$((s * 2))" "$((s * 2))" "$BIG" --out "$SET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$SET" -o "$OUT"
echo "Wrote $OUT ($(du -h "$OUT" | cut -f1))"
