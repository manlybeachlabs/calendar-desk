#!/bin/bash
# Makes the screenshots in docs/images/ from demo data only (Tests/fixtures/sample.ics and a fake clock).
#
#   scripts/make-screenshots.sh              all images
#   scripts/make-screenshots.sh idle         idle-beach.png and idle-moon.png
#   scripts/make-screenshots.sh menu         hero.png and menu-docs.png
#   scripts/make-screenshots.sh settings     settings.png
#   scripts/make-screenshots.sh first-run    first-run.png
#   scripts/make-screenshots.sh dmg          dmg.png (needs dist/ManlyCalendar-<version>.dmg)
#   scripts/make-screenshots.sh social       social-preview.png (needs hero.png)
#
# Run it inside a macOS desktop session (Terminal on a clean desktop, or a clean test Mac or virtual machine),
# NOT on a Mac whose menu bar shows your own calendar or apps: the pictures show real windows of this Mac.
# What it needs: Manly Calendar.app (default: dist/Manly Calendar.app, else /Applications/Manly Calendar.app; or APP=/path/Manly Calendar.app),
# and only tools that ship with macOS (screencapture, sips, osascript, hdiutil). Nothing is installed or changed:
# the app runs with a scratch settings folder and the fixed demo calendar; no network, no account, no personal data.
# macOS asks you once to let Terminal use Screen Recording (window captures) and Accessibility (the steps that open
# Manly Calendar's menu use System Events): System Settings > Privacy & Security. Without them screencapture returns nothing.
# Pictures are written at the screen's own resolution
# (twice as sharp on a Retina screen) and kept under 600 KB each.
#
# Menu bar pictures are cut out around Manly Calendar's own item, so they show nothing of other apps.
# Close other windows first: the DMG, Welcome and Settings pictures are single window captures (screencapture -l),
# but the menu is captured by its own window id as well, so the desktop behind never shows.
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="${OUT:-docs/images}"
VERSION="$(tr -d '[:space:]' < VERSION)"
APP="${APP:-}"
[ -n "$APP" ] || { [ -d "dist/Manly Calendar.app" ] && APP="$PWD/dist/Manly Calendar.app" || APP="/Applications/Manly Calendar.app"; }
BIN="$APP/Contents/MacOS/ManlyCalendar"
[ -x "$BIN" ] || { echo "Manly Calendar.app not found. Build it with scripts/build-release.sh or set APP=\"/path/Manly Calendar.app\""; exit 1; }
DMG="${DMG:-$PWD/dist/ManlyCalendar-$VERSION.dmg}"
MAX_KB=600

WORK="$(mktemp -d)"
HOME_DIR="$WORK/home"; mkdir -p "$HOME_DIR" "$WORK/pwa" "$WORK/apps" "$OUT"
cp Tests/fixtures/sample.ics "$WORK/sample.ics"
trap 'pkill -f "$BIN" 2>/dev/null || true; rm -rf "$WORK"' EXIT

# The demo day: Tuesday 1 December 2026, 09:00 (a busy day: Join buttons, documents and links), a Saturday noon (nothing left).
BUSY=2026-12-01T09:00:00+07:00
QUIET_DAY=2026-12-05T12:00:00+07:00
QUIET_NIGHT=2026-12-05T22:00:00+07:00

# ---- helpers ------------------------------------------------------------------------------------------------------
# JXA (JavaScript for Automation) ships with macOS: it lists windows (id, owner, title, layer, bounds) and draws the composites.
cat > "$WORK/windows.js" <<'JXA'
ObjC.import('CoreGraphics');
function run(argv) {
  var owner = argv[0] || '';
  var list = ObjC.deepUnwrap(ObjC.castRefToObject($.CGWindowListCopyWindowInfo($.kCGWindowListOptionOnScreenOnly, 0)));
  return list.filter(function (w) { return !owner || w.kCGWindowOwnerName === owner; }).map(function (w) {
    var b = w.kCGWindowBounds;
    return [w.kCGWindowNumber, w.kCGWindowLayer, w.kCGWindowOwnerName, w.kCGWindowName || '', b.X, b.Y, b.Width, b.Height].join('\t');
  }).join('\n');
}
JXA
cat > "$WORK/compose.js" <<'JXA'
ObjC.import('CoreGraphics'); ObjC.import('ImageIO'); ObjC.import('Foundation');
// compose.js hero <strip.png> <menu.png> <strip-offset-pt> <out.png>   the menu bar strip above the open menu, on a neutral background
// compose.js social <hero.png> <out.png>                                1280x640: headline and the hero picture
// Pure CoreGraphics (the AppKit drawing calls are not reachable from JavaScript for Automation on every macOS).
function load(path) { var src = $.CGImageSourceCreateWithURL($.NSURL.fileURLWithPath($(path)), $()); return $.CGImageSourceCreateImageAtIndex(src, 0, $()); }
function save(img, path) {
  var d = $.CGImageDestinationCreateWithURL($.NSURL.fileURLWithPath($(path)), $('public.png'), 1, $());
  $.CGImageDestinationAddImage(d, img, $());
  if (!$.CGImageDestinationFinalize(d)) throw new Error('could not write ' + path);
}
function canvas(w, h) { return $.CGBitmapContextCreate($(), w, h, 8, 0, $.CGColorSpaceCreateDeviceRGB(), $.kCGImageAlphaPremultipliedLast); }
function fill(ctx, r, g, b, a, x, y, w, h) { $.CGContextSetRGBFillColor(ctx, r / 255, g / 255, b / 255, a); $.CGContextFillRect(ctx, $.CGRectMake(x, y, w, h)); }
function words(ctx, str, x, y, size, a) {
  $.CGContextSelectFont(ctx, 'Helvetica-Bold', size, 1);   // 1: Mac Roman, plain ASCII text
  $.CGContextSetRGBFillColor(ctx, 1, 1, 1, a);
  $.CGContextShowTextAtPoint(ctx, x, y, str, str.length);
}
function run(argv) {
  if (argv[0] === 'hero') {
    var strip = load(argv[1]), menu = load(argv[2]), off = Number(argv[3]);
    var sw = Number($.CGImageGetWidth(strip)), sh = Number($.CGImageGetHeight(strip)), mw = Number($.CGImageGetWidth(menu)), mh = Number($.CGImageGetHeight(menu));
    var pad = 24, gap = 6, k = Math.round(sw / 164) || 1;                     // k: pixels per point (2 on a Retina screen)
    var W = Math.max(sw + off * k, mw) + 2 * pad, H = sh + gap + mh + 2 * pad;
    var ctx = canvas(W, H);
    fill(ctx, 236, 238, 241, 1, 0, 0, W, H);
    $.CGContextDrawImage(ctx, $.CGRectMake(pad + off * k, H - pad - sh, sw, sh), strip);   // the item sits at the menu's left edge
    $.CGContextDrawImage(ctx, $.CGRectMake(pad, H - pad - sh - gap - mh, mw, mh), menu);
    save($.CGBitmapContextCreateImage(ctx), argv[4]);
  } else if (argv[0] === 'social') {
    var hero = load(argv[1]), hw = Number($.CGImageGetWidth(hero)), hh = Number($.CGImageGetHeight(hero)), W = 1280, H = 640;
    var ctx = canvas(W, H);
    for (var y = 0; y < H; y++) { var t = y / H; fill(ctx, 247 + 8 * t, 168 - 46 * t, 74 + 15 * t, 1, 0, y, W, 1); }   // CG's y = 0 is the bottom: sand there, coral at the top
    words(ctx, 'Your next meeting,', 70, 360, 60, 1);
    words(ctx, 'in your menu bar.', 70, 290, 60, 1);
    words(ctx, 'Free for Mac. Open source.', 70, 225, 28, 0.92);
    // The dot between the two names is drawn, not typed: the font call takes Mac Roman bytes and a non-ASCII character breaks its length.
    words(ctx, 'Manly Calendar', 70, 60, 22, 0.85);
    var p = $.CGContextGetTextPosition(ctx); var dx = p.x + 12;
    $.CGContextSetRGBFillColor(ctx, 1, 1, 1, 0.85); $.CGContextFillEllipseInRect(ctx, $.CGRectMake(dx - 2.5, 60 + 6, 5, 5));
    words(ctx, 'Manly Beach Labs', dx + 14, 60, 22, 0.85);
    var k = Math.min(560 / hh, 560 / hw, 1), w2 = hw * k, h2 = hh * k, x = W - 70 - w2, y = (H - h2) / 2;
    for (var i = 4; i >= 1; i--) fill(ctx, 0, 0, 0, 0.045, x - 2 * i, y - 2 * i - 5, w2 + 4 * i, h2 + 4 * i);   // a soft shadow
    $.CGContextSetInterpolationQuality(ctx, 3);
    $.CGContextDrawImage(ctx, $.CGRectMake(x, y, w2, h2), hero);
    save($.CGBitmapContextCreateImage(ctx), argv[2]);
  }
}
JXA

# window_id <owner> <title> [min-layer]: the id of the first on-screen window of that app with that title
window_id() {
  osascript -l JavaScript "$WORK/windows.js" "$1" | awk -F'\t' -v t="$2" -v l="${3:--1}" '($4 == t || t == "*") && $2 >= l { print $1; exit }'
}
window_bounds() { osascript -l JavaScript "$WORK/windows.js" "$1" | awk -F'\t' -v id="$2" '$1 == id { print $5, $6, $7, $8 }'; }
wait_window() {   # wait_window <owner> <title> [min-layer]: id, waits up to 15 s
  local id=""; for _ in $(seq 1 60); do id="$(window_id "$1" "$2" "${3:--1}")"; [ -n "$id" ] && break; sleep 0.25; done
  [ -n "$id" ] || { echo "No window '$2' of $1 appeared." >&2; return 1; }
  echo "$id"
}

# launch_app <name> VAR=value ...: a fresh Manly Calendar with demo data and its own settings folder
launch_app() {
  local name="$1"; shift
  pkill -f "$BIN" 2>/dev/null || true; sleep 0.5
  rm -rf "$WORK/$name"; mkdir -p "$WORK/$name/home" "$WORK/$name/pwa" "$WORK/$name/apps"
  case " $* " in *" FIRSTRUN=1 "*) ;; *) touch "$WORK/$name/home/first-run-done" ;; esac
  local extra=(); for kv in "$@"; do [ "$kv" = FIRSTRUN=1 ] || extra+=("$kv"); done
  env NEXTCAL_HOME="$WORK/$name/home" NEXTCAL_PWA_DIR="$WORK/$name/pwa" NEXTCAL_APPS_DIR="$WORK/$name/apps" \
      NEXTCAL_OPEN_LOG="$WORK/$name/open.log" NEXTCAL_TZ=Asia/Ho_Chi_Minh NEXTCAL_NO_LOGIN_ITEM=1 NEXTCAL_DEBUG=1 \
      NEXTCAL_ICS_FILE="$WORK/sample.ics" ${extra[@]+"${extra[@]}"} "$BIN" >"$WORK/$name/app.log" 2>&1 &
  for _ in $(seq 1 40); do grep -q "windowFrame" "$WORK/$name/app.log" 2>/dev/null && break; sleep 0.25; done
  sleep 1
}

# status_item_rect <name>: "x y w h" of Manly Calendar's menu bar item in screen points (from the app's debug log)
status_item_rect() {
  local l x w; l="$(grep windowFrame "$WORK/$1/app.log" | tail -1)"
  x="$(echo "$l" | sed -E 's/.*Optional\(\(([0-9.]+), .*/\1/')"; w="$(echo "$l" | sed -E 's/.*\([0-9.]+, [0-9.]+, ([0-9.]+), .*/\1/')"
  echo "${x%.*} 0 ${w%.*} 30"
}

# strip <name> <out> <left-pad>: only Manly Calendar's item, cut out of the menu bar
strip() {
  local r x w; read -r x _ w _ <<<"$(status_item_rect "$1")"
  screencapture -x -R"$((x - $3)),0,$((w + $3 + 8)),30" "$2"
}

# shrink <png>: keeps a picture under the size limit (scales down in steps, never below half)
shrink() {
  local f="$1" kb; kb=$(( $(stat -f %z "$f") / 1024 ))
  local w; w="$(sips -g pixelWidth "$f" | awk '/pixelWidth/ {print $2}')"
  while [ "$kb" -ge "$MAX_KB" ]; do w=$(( w * 85 / 100 )); sips --resampleWidth "$w" "$f" >/dev/null; kb=$(( $(stat -f %z "$f") / 1024 )); done
}

# click_menu_item <menu-item-title|"">: with System Events; "" only opens Manly Calendar's menu
open_status_menu() {
  osascript -e 'tell application "System Events" to tell process "Manly Calendar" to click menu bar item 1 of menu bar 2' >/dev/null
  sleep 0.8
}
click_menu_item() {
  osascript -e "tell application \"System Events\" to tell process \"Manly Calendar\" to click menu item \"$1\" of menu 1 of menu bar item 1 of menu bar 2" >/dev/null
}

# ---- the images ---------------------------------------------------------------------------------------------------
make_idle() {
  echo "idle-beach.png, idle-moon.png"
  launch_app idle-day NEXTCAL_NOW="$QUIET_DAY" NEXTCAL_FAKE_DEPS=ready
  strip idle-day "$WORK/idle-beach.png" 40
  launch_app idle-night NEXTCAL_NOW="$QUIET_NIGHT" NEXTCAL_FAKE_DEPS=ready
  strip idle-night "$WORK/idle-moon.png" 40
  for n in idle-beach idle-moon; do
    # small pictures are shown larger so the icon is readable in the README (nearest-neighbour keeps it crisp)
    local w; w="$(sips -g pixelWidth "$WORK/$n.png" | awk '/pixelWidth/ {print $2}')"
    sips --resampleWidth $((w * 4)) "$WORK/$n.png" --out "$OUT/$n.png" >/dev/null; shrink "$OUT/$n.png"
  done
}

make_menu() {
  echo "hero.png, menu-docs.png"
  launch_app busy NEXTCAL_NOW="$BUSY" NEXTCAL_FAKE_DEPS=ready
  strip busy "$WORK/item.png" 0
  open_status_menu
  local id b; id="$(wait_window "Manly Calendar" '*' 101)" || return 1     # a menu is a window above the normal window layers
  screencapture -x -o -l "$id" "$WORK/menu.png"
  b="$(window_bounds "Manly Calendar" "$id")"; echo "  menu window $id: $b"
  osascript -e 'tell application "System Events" to key code 53' >/dev/null   # Esc closes the menu
  # hero: the menu bar item above the open menu; the menu starts a few points left of the item, so the strip is shifted by that difference
  local ix offset; read -r ix _ <<<"$(status_item_rect busy)"
  offset=$(( ix - $(echo "$b" | awk '{printf "%d", $1}') )); [ "$offset" -ge 0 ] || offset=0
  osascript -l JavaScript "$WORK/compose.js" hero "$WORK/item.png" "$WORK/menu.png" "$offset" "$OUT/hero.png"; shrink "$OUT/hero.png"
  # menu-docs: the menu cut to one event with its documents (Planning review): its rows start about 118 pt below the menu's top, 150 pt tall
  local pw ph k top="${MENU_DOCS_TOP:-118}" height="${MENU_DOCS_HEIGHT:-150}"
  pw="$(sips -g pixelWidth "$WORK/menu.png" | awk '/pixelWidth/ {print $2}')"
  k="$(echo "$pw $(echo "$b" | awk '{print $3}')" | awk '{printf "%d", $1 / $2 + 0.5}')"; [ "$k" -ge 1 ] || k=1
  cp "$WORK/menu.png" "$WORK/menu-docs.png"
  sips --cropToHeightWidth $((height * k)) "$pw" --cropOffset $((top * k)) 0 "$WORK/menu-docs.png" >/dev/null
  cp "$WORK/menu-docs.png" "$OUT/menu-docs.png"; shrink "$OUT/menu-docs.png"
}

make_settings() {
  echo "settings.png"
  launch_app settings NEXTCAL_NOW="$BUSY" NEXTCAL_FAKE_DEPS=ready
  open_status_menu
  click_menu_item "Settings & About…"
  local id; id="$(wait_window "Manly Calendar" 'Settings & About')" || return 1
  sleep 0.8
  screencapture -x -o -l "$id" "$OUT/settings.png"; shrink "$OUT/settings.png"
}

make_first_run() {
  echo "first-run.png"
  launch_app first-run FIRSTRUN=1 NEXTCAL_NOW="$BUSY" NEXTCAL_FAKE_FREE_SPACE=ok NEXTCAL_FAKE_DEPS=missing:brew,clt,firefoxpwa,runtime
  local id; id="$(wait_window "Manly Calendar" 'Welcome to Manly Calendar!')" || return 1
  sleep 1
  screencapture -x -o -l "$id" "$OUT/first-run.png"; shrink "$OUT/first-run.png"
}

make_dmg() {
  echo "dmg.png"
  [ -f "$DMG" ] || { echo "No $DMG: run scripts/build-release.sh first."; return 1; }
  hdiutil detach "/Volumes/Manly Calendar" >/dev/null 2>&1 || true
  hdiutil attach -quiet -readonly "$DMG" >/dev/null
  open "/Volumes/Manly Calendar"
  local id; id="$(wait_window Finder "Manly Calendar")" || return 1
  sleep 1.5
  screencapture -x -o -l "$id" "$OUT/dmg.png"; shrink "$OUT/dmg.png"
  hdiutil detach -quiet "/Volumes/Manly Calendar" >/dev/null 2>&1 || true
}

make_social() {
  echo "social-preview.png"
  [ -f "$OUT/hero.png" ] || { echo "No $OUT/hero.png: run the menu step first."; return 1; }
  osascript -l JavaScript "$WORK/compose.js" social "$OUT/hero.png" "$OUT/social-preview.png"; shrink "$OUT/social-preview.png"
}

case "${1:-all}" in
  idle) make_idle ;;
  menu) make_menu ;;
  settings) make_settings ;;
  first-run) make_first_run ;;
  dmg) make_dmg ;;
  social) make_social ;;
  all) make_idle; make_menu; make_settings; make_first_run; make_dmg; make_social ;;
  -h|--help) sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//' ;;
  *) echo "Unknown step: $1 (try --help)"; exit 2 ;;
esac
echo "Done. Look at every picture in $OUT before you commit it: no personal data, only Manly Calendar's own menu bar item."
