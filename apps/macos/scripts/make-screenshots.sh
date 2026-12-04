#!/bin/bash
# Makes the screenshots in docs/images/ from demo data only (shared/tests/fixtures/sample.ics and a fake clock).
#
#   scripts/make-screenshots.sh              all images
#   scripts/make-screenshots.sh idle         idle-beach.png and idle-moon.png
#   scripts/make-screenshots.sh menu         hero.png and menu-docs.png
#   scripts/make-screenshots.sh settings     settings.png (the Settings & More window, two made-up accounts) and accounts.png (its accounts part)
#   scripts/make-screenshots.sh signal       the menu bar item at 2 minutes, 1 minute and the start (frames in FRAMES=/tmp/cd-frames)
#   scripts/make-screenshots.sh reminders    notice-light/dark.png, fullscreen-light/dark.png and the menu bar frames (real clock: about 6 minutes)
#   scripts/make-screenshots.sh first-run    first-run.png (the Welcome window, install stage)
#   scripts/make-screenshots.sh dmg          dmg.png (needs dist/CalendarDesk-<version>.dmg, built with scripts/build-release.sh)
#   scripts/make-screenshots.sh social       social-preview.png, 1280 x 640, drawn by scripts/make-social-preview.swift (the brand light logo,
#                                            "Calendar Desk", "Manly Beach Labs" and "Google Calendar on your desk."); needs no screen and no other picture
#
# Run it inside a macOS desktop session (Terminal on a clean desktop, or a clean test Mac or virtual machine),
# NOT on a Mac whose menu bar shows your own calendar or apps: the pictures show real windows of this Mac.
# What it needs: Calendar Desk.app (default: dist/Calendar Desk.app, else /Applications/Calendar Desk.app; or APP=/path/Calendar Desk.app),
# and only tools that ship with macOS (screencapture, sips, osascript, hdiutil). Nothing is installed or changed:
# the app runs with a scratch settings folder and the fixed demo calendar; no network, no account, no personal data.
# macOS asks you once to let Terminal use Screen Recording (window captures) and Accessibility (the steps that open
# Calendar Desk's menu use System Events): System Settings > Privacy & Security. Without them screencapture returns nothing.
# Pictures are written at the screen's own resolution
# (twice as sharp on a Retina screen) and kept under 600 KB each.
#
# Pictures show the Calendar Desk windows by their titles: "Welcome to Calendar Desk!" and "Settings & More".
# Menu bar pictures are cut out around Calendar Desk's own item, so they show nothing of other apps.
# Close other windows first: the DMG, Welcome and Settings pictures are single window captures (screencapture -l),
# but the menu is captured by its own window id as well, so the desktop behind never shows.
set -euo pipefail
cd "$(dirname "$0")/.."   # apps/macos, the Swift package root
ROOT="$(cd ../.. && pwd)"   # the repo root: VERSION, docs/images, shared/

OUT="${OUT:-$ROOT/docs/images}"
VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION")"
APP="${APP:-}"
[ -n "$APP" ] || APP="$PWD/dist/Calendar Desk.app"   # never the installed app: it may be signed in to a real Google account
[ -x "$APP/Contents/MacOS/CalendarDesk" ] || { echo "Calendar Desk.app not found. Build it with scripts/build-release.sh or set APP=\"/path/Calendar Desk.app\""; exit 1; }
DMG="${DMG:-$PWD/dist/CalendarDesk-$VERSION.dmg}"
MAX_KB=600

WORK="$(mktemp -d)"
HOME_DIR="$WORK/home"; mkdir -p "$HOME_DIR" "$WORK/pwa" "$WORK/apps" "$OUT"
cp "$ROOT/shared/tests/fixtures/sample.ics" "$WORK/sample.ics"
# A copy with its own bundle id: it never hands over to (or takes over from) a Calendar Desk already running on this Mac, and
# every step below targets this copy by its process id (APP_PID), never by the name "Calendar Desk".
SHOT_APP="$WORK/Calendar Desk.app"
ditto "$APP" "$SHOT_APP"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.manlybeachlabs.calendar.screenshots" "$SHOT_APP/Contents/Info.plist"
codesign --force --sign - "$SHOT_APP" >/dev/null 2>&1
BIN="$SHOT_APP/Contents/MacOS/CalendarDesk"
APP_PID=""; BACKDROP_PID=""
stop_app() { [ -n "$APP_PID" ] && kill "$APP_PID" 2>/dev/null; APP_PID=""; sleep 0.5; }
trap 'stop_app; [ -n "$BACKDROP_PID" ] && kill "$BACKDROP_PID" 2>/dev/null; rm -rf "$WORK"' EXIT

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
  return list.filter(function (w) { return !owner || (/^[0-9]+$/.test(owner) ? String(w.kCGWindowOwnerPID) === owner : w.kCGWindowOwnerName === owner); }).map(function (w) {
    var b = w.kCGWindowBounds;
    return [w.kCGWindowNumber, w.kCGWindowLayer, w.kCGWindowOwnerName, w.kCGWindowName || '', b.X, b.Y, b.Width, b.Height].join('\t');
  }).join('\n');
}
JXA
cat > "$WORK/compose.js" <<'JXA'
ObjC.import('CoreGraphics'); ObjC.import('ImageIO'); ObjC.import('Foundation');
// compose.js hero <strip.png> <menu.png> <strip-offset-pt> <out.png>   the menu bar strip above the open menu, on a neutral background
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

# launch_app <name> VAR=value ...: a fresh Calendar Desk with demo data and its own settings folder, in the light look the docs use
# (LOOK=dark for another look; a NEXTCAL_APPEARANCE among the values wins), whatever the Mac's own setting
launch_app() {
  local name="$1"; shift
  stop_app
  rm -rf "$WORK/$name"; mkdir -p "$WORK/$name/home" "$WORK/$name/pwa" "$WORK/$name/apps"
  case " $* " in *" FIRSTRUN=1 "*) ;; *) touch "$WORK/$name/home/first-run-done" ;; esac
  # SIGNAL_ONLY=1: notice off and no full-screen reminder, so the menu bar item can be seen at the start
  case " $* " in *" SIGNAL_ONLY=1 "*) echo '{"remindMinutes": -1, "animateMenuBar": true, "coverScreen": false, "coverScreenChosen": true}' > "$WORK/$name/home/reminders.json" ;; esac
  local extra=(); for kv in "$@"; do [ "$kv" = FIRSTRUN=1 ] || [ "$kv" = SIGNAL_ONLY=1 ] || extra+=("$kv"); done
  env NEXTCAL_HOME="$WORK/$name/home" NEXTCAL_PWA_DIR="$WORK/$name/pwa" NEXTCAL_APPS_DIR="$WORK/$name/apps" \
      NEXTCAL_OPEN_LOG="$WORK/$name/open.log" NEXTCAL_TZ=Asia/Ho_Chi_Minh NEXTCAL_NO_LOGIN_ITEM=1 NEXTCAL_DEBUG=1 \
      NEXTCAL_ICS_FILE="$WORK/sample.ics" NEXTCAL_APPEARANCE="${LOOK:-light}" ${extra[@]+"${extra[@]}"} "$BIN" >"$WORK/$name/app.log" 2>&1 &
  APP_PID=$!
  for _ in $(seq 1 40); do grep -q "windowFrame" "$WORK/$name/app.log" 2>/dev/null && break; sleep 0.25; done
  sleep 1
}

# status_item_rect <name>: "x y w h" of Calendar Desk's menu bar item in screen points (from the app's debug log)
status_item_rect() {
  local l x w; l="$(grep windowFrame "$WORK/$1/app.log" | tail -1)"
  x="$(echo "$l" | sed -E 's/.*Optional\(\(([0-9.]+), .*/\1/')"; w="$(echo "$l" | sed -E 's/.*\([0-9.]+, [0-9.]+, ([0-9.]+), .*/\1/')"
  echo "${x%.*} 0 ${w%.*} 30"
}

# strip <name> <out> <left-pad>: only Calendar Desk's item, cut out of the menu bar
strip() {
  local r x w; read -r x _ w _ <<<"$(status_item_rect "$1")"
  screencapture -x -R"$x,0,$w,30" "$2"   # only the item itself: never a neighbour of the menu bar
}

# crop <in> <out> <x> <y> <w> <h>: cut a rectangle out of a picture, in pixels from the top left (sips ignores an offset of 0)
cat > "$WORK/crop.swift" <<'SWIFT'
import Cocoa
let a = CommandLine.arguments
let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: a[1]) as CFURL, nil)!, img = CGImageSourceCreateImageAtIndex(src, 0, nil)!
let r = CGRect(x: Int(a[3])!, y: Int(a[4])!, width: Int(a[5])!, height: Int(a[6])!).intersection(CGRect(x: 0, y: 0, width: img.width, height: img.height))
let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: a[2]) as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(d, img.cropping(to: r)!, nil); CGImageDestinationFinalize(d)
SWIFT
swiftc -O "$WORK/crop.swift" -o "$WORK/crop" 2>/dev/null
crop() { "$WORK/crop" "$@"; }

# shrink <png>: keeps a picture under the size limit (scales down in steps, never below half)
shrink() {
  local f="$1" kb; kb=$(( $(stat -f %z "$f") / 1024 ))
  local w; w="$(sips -g pixelWidth "$f" | awk '/pixelWidth/ {print $2}')"
  while [ "$kb" -ge "$MAX_KB" ]; do w=$(( w * 85 / 100 )); sips --resampleWidth "$w" "$f" >/dev/null; kb=$(( $(stat -f %z "$f") / 1024 )); done
}

# front_ok: the app in front is this copy or the backdrop (never Finder or anything else): no click otherwise
printf 'import Cocoa\nprint(NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0)\n' > "$WORK/front.swift"
swiftc "$WORK/front.swift" -o "$WORK/front" 2>/dev/null
front_ok() {
  local f; f="$("$WORK/front")"
  case "$f" in "$APP_PID"|"$BACKDROP_PID") return 0 ;; esac
  # bring our own backdrop forward (no click on the other app), then check again
  [ -n "$BACKDROP_PID" ] && open "$WORK/Backdrop.app" && sleep 1
  for _ in $(seq 1 40); do   # wait up to 20 s for someone else's window (a Finder window of a disk image) to go
    sleep 0.5; f="$("$WORK/front")"
    case "$f" in "$APP_PID"|"$BACKDROP_PID") return 0 ;; esac
  done
  echo "Another app is in front (pid $f): step skipped." >&2; return 1
}
# click_menu_item <menu-item-title|"">: with System Events; "" only opens Calendar Desk's menu
open_status_menu() {
  front_ok || return 1
  osascript -e "tell application \"System Events\" to tell (first process whose unix id is $APP_PID) to click menu bar item 1 of last menu bar" >/dev/null
  sleep 0.8
}
click_menu_item() {
  osascript -e "tell application \"System Events\" to tell (first process whose unix id is $APP_PID) to click menu item \"$1\" of menu 1 of menu bar item 1 of last menu bar" >/dev/null
}


# ---- made-up accounts and reminders -------------------------------------------------------------------------------
# Two made-up Google accounts: the demo calendar as work@example.com, a small personal one as me@example.com.
cat > "$WORK/personal.ics" <<'ICS'
BEGIN:VCALENDAR
VERSION:2.0
PRODID:-//demo//EN
BEGIN:VEVENT
UID:yoga@demo
DTSTART;TZID=Asia/Ho_Chi_Minh:20261201T183000
DTEND;TZID=Asia/Ho_Chi_Minh:20261201T193000
SUMMARY:Yoga class
END:VEVENT
BEGIN:VEVENT
UID:family@demo
DTSTART;TZID=Asia/Ho_Chi_Minh:20261201T200000
DTEND;TZID=Asia/Ho_Chi_Minh:20261201T203000
SUMMARY:Family call
X-GOOGLE-CONFERENCE:https://meet.google.com/fam-ilyc-all
END:VEVENT
END:VCALENDAR
ICS
ACCOUNTS="$WORK/sample.ics|Work|work@example.com|#4085F5;$WORK/personal.ics|Personal|me@example.com|#33B373"

# soon_ics <file> <seconds>: one made-up meeting that starts that many seconds from now (real clock: reminders follow real time)
soon_ics() {
  local s e; s="$(date -u -v+"$2"S +%Y%m%dT%H%M%SZ)"; e="$(date -u -v+"$(( $2 + 1800 ))"S +%Y%m%dT%H%M%SZ)"
  printf 'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//demo//EN\r\nBEGIN:VEVENT\r\nUID:soon@demo\r\nDTSTART:%s\r\nDTEND:%s\r\nSUMMARY:Design review\r\nX-GOOGLE-CONFERENCE:https://meet.google.com/abc-defg-hij\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n' "$s" "$e" > "$1"
}
# seconds_to_start <file>: seconds until the meeting of soon_ics starts
seconds_to_start() {
  local s; s="$(grep DTSTART "$1" | cut -d: -f2 | tr -d '\r')"
  echo $(( $(date -u -j -f %Y%m%dT%H%M%SZ "$s" +%s) - $(date -u +%s) ))
}

# A made-up desktop behind the reminders (their glass blurs what is behind them): a soft wallpaper with two blank windows.
cat > "$WORK/backdrop.swift" <<'SWIFT'
import Cocoa
let app = NSApplication.shared; app.setActivationPolicy(.regular)
let plain = CommandLine.arguments.contains("plain")   // plain: the same light grey as the hero's frame, so the menu's corners blend in
final class Desk: NSView {
    override func draw(_ r: NSRect) {
        if plain { NSColor(red: 236 / 255, green: 238 / 255, blue: 241 / 255, alpha: 1).setFill(); bounds.fill(); return }
        NSGradient(colors: [NSColor(red: 0.62, green: 0.76, blue: 0.95, alpha: 1), NSColor(red: 0.96, green: 0.80, blue: 0.70, alpha: 1)])!.draw(in: bounds, angle: -35)
        for (x, y, w, h) in [(0.08, 0.18, 0.46, 0.58), (0.40, 0.08, 0.50, 0.52)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
            let f = NSRect(x: bounds.width * x, y: bounds.height * y, width: bounds.width * w, height: bounds.height * h)
            NSColor.white.withAlphaComponent(0.92).setFill(); NSBezierPath(roundedRect: f, xRadius: 12, yRadius: 12).fill()
            NSColor(white: 0.90, alpha: 1).setFill(); NSBezierPath(rect: NSRect(x: f.minX, y: f.maxY - 34, width: f.width, height: 22)).fill()
            for i in 0..<6 { NSColor(white: 0.86, alpha: 1).setFill(); NSBezierPath(roundedRect: NSRect(x: f.minX + 28, y: f.maxY - 80 - CGFloat(i) * 38, width: f.width * (i % 2 == 0 ? 0.7 : 0.5), height: 14), xRadius: 7, yRadius: 7).fill() }
        }
    }
}
var wins: [NSWindow] = []
for s in NSScreen.screens {
    // plain (behind the menu): above other apps' windows and dialogs (the menu's glass shows what is behind it), below the menu,
    // and not over the menu bar, whose item is cut out of the screen
    var f = s.frame; if plain { f.size.height -= s.frame.maxY - s.visibleFrame.maxY }
    let w = NSWindow(contentRect: f, styleMask: .borderless, backing: .buffered, defer: false)
    w.setFrame(f, display: true); w.contentView = Desk()
    w.level = plain ? NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue - 1) : .normal; w.orderFrontRegardless(); wins.append(w)
}
app.activate(ignoringOtherApps: true)
app.run()
SWIFT
start_backdrop() {   # start_backdrop [plain]
  [ -n "$BACKDROP_PID" ] && return 0
  local b="$WORK/Backdrop.app"; mkdir -p "$b/Contents/MacOS"
  swiftc -O "$WORK/backdrop.swift" -o "$b/Contents/MacOS/Backdrop" 2>/dev/null
  printf '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleExecutable</key><string>Backdrop</string><key>CFBundleIdentifier</key><string>com.manlybeachlabs.screenshot-backdrop</string><key>CFBundleName</key><string>Backdrop</string><key>CFBundlePackageType</key><string>APPL</string></dict></plist>' > "$b/Contents/Info.plist"
  open -n "$b" --args ${1:-desk}; sleep 2.5
  BACKDROP_PID="$(pgrep -f "$b/Contents/MacOS/Backdrop" | head -1)"
}
# region_of <window-id> <margin>: "x,y,w,h" around that window of this copy, never above the menu bar (the glass of the menu,
# the notice and the full-screen reminder only looks right in a screen capture, with the made-up desktop behind it)
printf 'import Cocoa\nlet s = NSScreen.screens[0]\nprint(Int(s.frame.maxY - s.visibleFrame.maxY))\n' > "$WORK/barh.swift"
swiftc "$WORK/barh.swift" -o "$WORK/barh" 2>/dev/null
region_of() {
  local x y w h m="$2" top; read -r x y w h <<<"$(window_bounds "$APP_PID" "$1")"; top="$("$WORK/barh")"
  x=$(( ${x%.*} - m )); w=$(( ${w%.*} + 2 * m )); local y2=$(( ${y%.*} + ${h%.*} + m )); y=$(( ${y%.*} - m )); [ "$y" -ge "$top" ] || y=$top
  echo "$x,$y,$w,$(( y2 - y ))"
}
# pid_windows: "id layer x y w h" of every on-screen window of this copy
pid_windows() { osascript -l JavaScript "$WORK/windows.js" "$APP_PID" | awk -F'\t' '{ print $1, $2, $5, $6, $7, $8 }'; }
# item_window: the id of this copy's menu bar item (a window in the menu bar, 22 to 37 points tall)
item_window() { pid_windows | awk '$4 < 5 && $6 <= 37 && $5 < 600 { print $1; exit }'; }
# wait_big_window <min-width> <min-height> [max-width]: the id of a window of this copy at least that big, waits up to 200 s
wait_big_window() {
  local id=""; for _ in $(seq 1 800); do id="$(pid_windows | awk -v w="$1" -v h="$2" -v mw="${3:-100000}" '$5 >= w && $6 >= h && $5 <= mw { print $1; exit }')"; [ -n "$id" ] && break; sleep 0.25; done
  [ -n "$id" ] || { echo "No window of at least $1 x $2 appeared." >&2; return 1; }
  echo "$id"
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
  start_backdrop plain
  launch_app busy NEXTCAL_NOW="$BUSY" NEXTCAL_FAKE_DEPS=ready NEXTCAL_ICS_FILES="$ACCOUNTS"
  strip busy "$WORK/item.png" 0
  open_status_menu
  local id b m=0; id="$(wait_window "$APP_PID" '*' 101)" || return 1     # a menu is a window above the normal window layers
  b="$(window_bounds "$APP_PID" "$id")"; echo "  menu window $id: $b"
  # Some macOS versions give the menu window a wide transparent border for its shadow (the menu is about 400 pt wide inside it),
  # others (macOS 27) give only the menu itself: then the capture takes a margin of M pt around it, so the shadow and the corners show.
  [ "$(echo "$b" | awk '{printf "%d", $3}')" -le 420 ] && m="${MENU_MARGIN:-13}"
  screencapture -x -R"$(region_of "$id" "$m")" "$WORK/menu.png"
  stop_app   # closes the menu without a key press
  local pw k; pw="$(sips -g pixelWidth "$WORK/menu.png" | awk '/pixelWidth/ {print $2}')"
  k="$(echo "$pw $m $(echo "$b" | awk '{print $3}')" | awk '{printf "%d", $1 / ($3 + 2 * $2) + 0.5}')"; [ "$k" -ge 1 ] || k=1   # pixels per point
  # hero: the menu bar item above the open menu; the menu starts a few points left of the item, so the strip is shifted by that difference
  local ix offset; read -r ix _ <<<"$(status_item_rect busy)"
  offset=$(( ix - $(echo "$b" | awk '{printf "%d", $1}') + m )); [ "$offset" -ge 0 ] || offset=0
  osascript -l JavaScript "$WORK/compose.js" hero "$WORK/item.png" "$WORK/menu.png" "$offset" "$WORK/hero.png"
  local hh; hh="$(sips -g pixelHeight "$WORK/hero.png" | awk '/pixelHeight/ {print $2}')"
  if [ "$m" -gt 0 ]; then   # the menu with 13 pt of the light grey around it (the menu's left edge is at 24 px + M pt in hero.png)
    crop "$WORK/hero.png" "$OUT/hero.png" $(( 24 + (m - 13) * k )) 14 $(( 426 * k )) $(( hh - 24 - m * k + 13 * k - 14 ))
  else
    crop "$WORK/hero.png" "$OUT/hero.png" 86 14 426 $(( hh - 80 ))
  fi
  shrink "$OUT/hero.png"
  crop "$OUT/hero.png" "$OUT/hero-top.png" 0 0 426 "${HERO_TOP_HEIGHT:-284}"   # ends under a whole row ("+3 more")
  # menu-docs: the menu cut to one event with its documents (Planning review): its rows start about 109 pt below the top of the menu, 128 pt tall
  local top height="${MENU_DOCS_HEIGHT:-128}" left
  if [ "$m" -gt 0 ]; then
    # the margin above the menu is cut where it would reach into the menu bar (region_of): the room left above it, in points
    local ph mt; ph="$(sips -g pixelHeight "$WORK/menu.png" | awk '/pixelHeight/ {print $2}')"
    mt=$(( ph / k - $(echo "$b" | awk '{printf "%d", $4}') - m )); [ "$mt" -ge 0 ] || mt=0
    top="${MENU_DOCS_TOP:-$(( mt + 109 ))}"; left="${MENU_DOCS_LEFT:-$(( m - 5 ))}"
  else top="${MENU_DOCS_TOP:-114}"; left="${MENU_DOCS_LEFT:-70}"; fi
  # the capture is wider than the menu (its shadow): MENU_DOCS_LEFT and MENU_DOCS_WIDTH keep only the menu
  crop "$WORK/menu.png" "$OUT/menu-docs.png" $(( left * k )) $((top * k)) $(( ${MENU_DOCS_WIDTH:-410} * k )) $((height * k)); shrink "$OUT/menu-docs.png"
}

# reminders <light|dark>: the corner notice (2 minutes before), the menu bar item at 2 minutes, 1 minute and the start, and the
# full-screen reminder at the start, with one made-up meeting a few minutes from now (takes about 3 minutes)
make_reminders() {
  local look="$1" lead=150 sfx="$1"
  echo "notice-$sfx.png, fullscreen-$sfx.png"
  start_backdrop
  soon_ics "$WORK/soon.ics" "$lead"
  launch_app "rem-$sfx" NEXTCAL_ICS_FILE="$WORK/soon.ics" NEXTCAL_APPEARANCE="$look" NEXTCAL_ALLOW_CAPTURE=1 NEXTCAL_FAKE_MIC=off NEXTCAL_FAKE_DEPS=ready
  local id t
  id="$(wait_big_window 250 60 700)" || return 1; sleep 1.2           # the notice: 2 minutes before
  screencapture -x -R"$(region_of "$id" 16)" "$WORK/notice-$sfx.png"
  local nw nh; nw="$(sips -g pixelWidth "$WORK/notice-$sfx.png" | awk '/pixelWidth/ {print $2}')"; nh="$(sips -g pixelHeight "$WORK/notice-$sfx.png" | awk '/pixelHeight/ {print $2}')"
  crop "$WORK/notice-$sfx.png" "$OUT/notice-$sfx.png" 0 4 "$nw" $(( nh - 18 )); shrink "$OUT/notice-$sfx.png"
  t="$(seconds_to_start "$WORK/soon.ics")"; [ "$t" -gt 0 ] && sleep "$t"
  id="$(wait_big_window 1000 600)" || return 1; sleep 1.5               # the start: the full-screen reminder
  screencapture -x -R"$(region_of "$id" 0 | awk -F, -v t="$("$WORK/barh")" '{ print $1 "," $2 - t "," $3 "," $4 + t }')" "$WORK/fullscreen-$sfx.png"
  sips --resampleWidth 1280 "$WORK/fullscreen-$sfx.png" --out "$WORK/fs.png" >/dev/null
  local fh; fh="$(sips -g pixelHeight "$WORK/fs.png" | awk '/pixelHeight/ {print $2}')"   # the card with a margin of blur: no menu bar, no footer
  crop "$WORK/fs.png" "$OUT/fullscreen-$sfx.png" 150 $(( fh * 5 / 24 )) 980 $(( fh * 11 / 18 )); shrink "$OUT/fullscreen-$sfx.png"
  stop_app
}

# signal: the menu bar item 2 minutes before (still), 1 minute before (it glows) and at the start (red), notice and full screen off;
# the three frames side by side in menubar-signal.png (takes about 70 seconds)
# compose_signal <still> <glow> <red> <out>: the three frames side by side, twice as large, each with a caption under it
compose_signal() {
  cat > "$WORK/signal.swift" <<'SWIFT'
import Cocoa
let a = CommandLine.arguments
let imgs = a[1...3].map { NSImage(contentsOfFile: $0)! }, caps = ["2 minutes before", "1 minute before: it glows", "At the start: red, until you click"]
let w = imgs.map { $0.size.width * 2 }.max()!, h = imgs[0].size.height * 2, gap: CGFloat = 24, pad: CGFloat = 16, capH: CGFloat = 22
let size = NSSize(width: pad * 2 + w * 3 + gap * 2, height: pad * 2 + h + capH)
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSColor(red: 236 / 255, green: 238 / 255, blue: 241 / 255, alpha: 1).setFill(); NSRect(origin: .zero, size: size).fill()
for (i, img) in imgs.enumerated() {
    let x = pad + CGFloat(i) * (w + gap)
    NSGraphicsContext.current?.imageInterpolation = .high
    let r = NSRect(x: x, y: pad + capH, width: img.size.width * 2, height: h)
    NSBezierPath(roundedRect: r, xRadius: 8, yRadius: 8).addClip(); img.draw(in: r); NSGraphicsContext.current?.cgContext.resetClip()
    let p = NSMutableParagraphStyle(); p.alignment = .center
    (caps[i] as NSString).draw(in: NSRect(x: x, y: pad - 2, width: img.size.width * 2, height: capH), withAttributes: [.font: NSFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: NSColor(white: 0.25, alpha: 1), .paragraphStyle: p])
}
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[4]))
SWIFT
  swiftc -O "$WORK/signal.swift" -o "$WORK/signal" 2>/dev/null && "$WORK/signal" "$@" && shrink "$4"
}

make_signal() {
  echo "menubar-signal.png"
  soon_ics "$WORK/soon.ics" 66
  launch_app signal SIGNAL_ONLY=1 NEXTCAL_ICS_FILE="$WORK/soon.ics" NEXTCAL_FAKE_MIC=off NEXTCAL_FAKE_DEPS=ready
  strip signal "$WORK/bar-0.png" 0                                    # more than a minute before: still
  local t; t="$(seconds_to_start "$WORK/soon.ics")"; sleep $(( t - 60 + 2 ))
  for i in 1 2 3 4 5 6; do strip signal "$WORK/bar-1-$i.png" 0; sleep 0.35; done   # 1 minute before: it breathes; the brightest frame is kept
  t="$(seconds_to_start "$WORK/soon.ics")"; sleep $(( t + 3 ))
  strip signal "$WORK/bar-2.png" 0                                    # the start: red
  mkdir -p "${FRAMES:=/tmp/cd-frames}"; cp "$WORK"/bar-*.png "$FRAMES/"
  stop_app
  compose_signal "$WORK/bar-0.png" "$WORK/bar-1-${SIGNAL_GLOW_FRAME:-2}.png" "$WORK/bar-2.png" "$OUT/menubar-signal.png"
}

make_settings() {
  echo "settings.png"
  start_backdrop
  launch_app settings NEXTCAL_NOW="$BUSY" NEXTCAL_FAKE_DEPS=ready NEXTCAL_ICS_FILES="$ACCOUNTS"
  open_status_menu
  click_menu_item "Settings & More…"
  local id; id="$(wait_window "$APP_PID" 'Settings & More')" || return 1
  sleep 1.5
  screencapture -x -o -l "$id" "$OUT/settings.png"; shrink "$OUT/settings.png"
  # accounts.png: only the Calendars and Accounts part (ACCOUNTS_TOP and ACCOUNTS_HEIGHT in points, from the window's top) (592: under the Join shortcut row of 0.3.1)
  local sk; sk=$(( $(sips -g pixelWidth "$OUT/settings.png" | awk '/pixelWidth/ {print $2}') / 460 )); [ "$sk" -ge 1 ] || sk=1
  crop "$OUT/settings.png" "$OUT/accounts.png" 0 $(( ${ACCOUNTS_TOP:-592} * sk )) $(( 460 * sk )) $(( ${ACCOUNTS_HEIGHT:-180} * sk ))
}

make_first_run() {
  echo "first-run.png"
  launch_app first-run FIRSTRUN=1 NEXTCAL_NOW="$BUSY" NEXTCAL_FAKE_FREE_SPACE=ok NEXTCAL_FAKE_DEPS=missing:runtime   # a new Mac: only Mozilla's Firefox is missing (firefoxpwa is inside the app)
  local id; id="$(wait_window "$APP_PID" 'Welcome to Calendar Desk!')" || return 1
  sleep 1
  screencapture -x -o -l "$id" "$OUT/first-run.png"; shrink "$OUT/first-run.png"
}

make_dmg() {
  echo "dmg.png"
  [ -f "$DMG" ] || { echo "No $DMG: run scripts/build-release.sh first."; return 1; }
  hdiutil detach "/Volumes/Calendar Desk" >/dev/null 2>&1 || true
  hdiutil attach -quiet -readonly "$DMG" >/dev/null
  open "/Volumes/Calendar Desk"
  local id; id="$(wait_window Finder "Calendar Desk")" || return 1
  sleep 1.5
  screencapture -x -o -l "$id" "$OUT/dmg.png"; shrink "$OUT/dmg.png"
  hdiutil detach -quiet "/Volumes/Calendar Desk" >/dev/null 2>&1 || true
}

make_social() {
  echo "social-preview.png"
  local logo="$ROOT/shared/brand/calendar-desk/png/calendar-desk-light-logo/1024.png"
  [ -f "$logo" ] || { echo "No $logo (the brand light logo)."; return 1; }
  swiftc -O scripts/make-social-preview.swift -o "$WORK/make-social-preview"
  "$WORK/make-social-preview" "$logo" "$OUT/social-preview.png"; shrink "$OUT/social-preview.png"
}

case "${1:-all}" in
  idle) make_idle ;;
  menu) make_menu ;;
  settings) make_settings ;;
  reminders) make_reminders light; make_reminders dark ;;
  signal) make_signal ;;
  compose-signal) WORK2="${FRAMES:-/tmp/cd-frames}"; compose_signal "$WORK2/bar-0.png" "$WORK2/bar-1-${SIGNAL_GLOW_FRAME:-2}.png" "$WORK2/bar-2.png" "$OUT/menubar-signal.png" ;;
  first-run) make_first_run ;;
  dmg) make_dmg ;;
  social) make_social ;;
  all) make_idle; make_menu; make_settings; make_reminders light; make_reminders dark; make_signal; make_first_run; make_dmg; make_social ;;
  -h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//' ;;
  *) echo "Unknown step: $1 (try --help)"; exit 2 ;;
esac
echo "Done. Look at every picture in $OUT before you commit it: no personal data, only Calendar Desk's own menu bar item."
