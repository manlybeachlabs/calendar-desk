#!/bin/bash
# Builds Calendar Desk.app (universal: Apple silicon + Intel) and the download for GitHub Releases.
#
#   scripts/build-release.sh               dist/Calendar Desk.app, dist/CalendarDesk-<version>.dmg and dist/CalendarDesk-<version>.dmg.sha256
#   scripts/build-release.sh --app-only    only dist/Calendar Desk.app (no disk image)
#   scripts/build-release.sh --native      build only for this Mac's chip (faster; scripts/install.sh uses it)
#
# Signing is ad-hoc by default: it runs on any Mac, but macOS asks the user to confirm the first open.
# A Developer ID signature is used only when you name it yourself (it is never picked up automatically):
#   SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" scripts/build-release.sh
# Notarizing (Apple checks the app, so macOS opens it without a warning) happens only when SIGN_IDENTITY is set,
# NOTARY_PROFILE names a profile stored with `xcrun notarytool store-credentials`, and NO_NOTARIZE is not 1:
#   SIGN_IDENTITY="..." NOTARY_PROFILE="my-notary-profile" scripts/build-release.sh
# See docs/releasing.md for the whole release routine.
set -euo pipefail
cd "$(dirname "$0")/.."

APP_ONLY=0; NATIVE=0
for arg in "$@"; do
  case "$arg" in
    --app-only) APP_ONLY=1 ;;
    --native) NATIVE=1 ;;
    -h|--help) sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unknown option: $arg (try --help)"; exit 2 ;;
  esac
done

command -v swift >/dev/null || { echo "Swift is missing. Install the Xcode command line tools:  xcode-select --install"; exit 1; }

VERSION="$(tr -d '[:space:]' < VERSION)"
BUILD="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
BUNDLE_ID="com.manlybeachlabs.calendar"
APP_NAME="Calendar Desk"
EXE_NAME="CalendarDesk"        # the program inside the app: no space, so scripts and process lists need no quoting
SIGN_IDENTITY="${SIGN_IDENTITY:-}"
NOTARY_PROFILE="${NOTARY_PROFILE:-}"
DIST="dist"
APP="$DIST/$APP_NAME.app"
DMG="$DIST/CalendarDesk-$VERSION.dmg"   # no spaces: easy download URLs

[ -f assets/AppIcon.icns ] || scripts/make-icon.sh

echo "==> Building $APP_NAME $VERSION (build $BUILD)"
if [ "$NATIVE" = 1 ]; then
  ARCH_FLAGS=()
else
  ARCH_FLAGS=(--arch arm64 --arch x86_64)
fi
swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}
BIN="$(swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)/$EXE_NAME"
[ -x "$BIN" ] || { echo "Build output not found: $BIN"; exit 1; }

echo "==> Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$EXE_NAME"
cp assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp THIRD-PARTY-NOTICES.md "$APP/Contents/Resources/THIRD-PARTY-NOTICES.md"   # the BSD-2 notice of the Homebrew lines the setup script uses
cp assets/AppIcon-dark.icns "$APP/Contents/Resources/AppIcon-dark.icns"   # the dark logo, for windows in dark appearance (see Brand.swift)
cat > "$APP/Contents/Info.plist" <<PLIST_EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleName</key><string>$APP_NAME</string>
  <key>CFBundleDisplayName</key><string>$APP_NAME</string>
  <key>CFBundleExecutable</key><string>$EXE_NAME</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD</string>
  <key>LSUIElement</key><true/>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSHumanReadableCopyright</key><string>© 2026 Manly Beach Labs</string>
</dict></plist>
PLIST_EOF
plutil -lint "$APP/Contents/Info.plist" >/dev/null
chmod +x "$APP/Contents/MacOS/$EXE_NAME"

if [ -n "$SIGN_IDENTITY" ]; then
  SIGN_KIND="Developer ID ($SIGN_IDENTITY)"
  echo "==> Signing the app with: $SIGN_IDENTITY"
  codesign --force --deep --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP"
else
  SIGN_KIND="ad-hoc"
  echo "==> Signing the app ad-hoc (set SIGN_IDENTITY to use a Developer ID)"
  codesign --force --deep --options runtime --sign - "$APP"
fi
codesign --verify --deep --strict "$APP"

NOTARIZED="no"
if [ "$APP_ONLY" = 1 ]; then
  echo
  echo "App:       $APP"
  echo "Version:   $VERSION (build $BUILD)"
  echo "Archs:     $(lipo -archs "$APP/Contents/MacOS/$EXE_NAME")"
  echo "Signature: $SIGN_KIND"
  exit 0
fi

echo "==> Creating $DMG"
WORK="$(mktemp -d)"
MNT="$WORK/mnt"
cleanup() { hdiutil detach "$MNT" -quiet -force >/dev/null 2>&1 || true; rm -rf "$WORK"; }
trap cleanup EXIT
mkdir "$WORK/stage"
cp -R "$APP" "$WORK/stage/"
ln -s /Applications "$WORK/stage/Applications"
cp assets/AppIcon.icns "$WORK/stage/.VolumeIcon.icns"   # the brand light logo is the volume icon
# The window background (an arrow and "Drag Calendar Desk to Applications"), drawn by a small AppKit program at 540x360 and @2x,
# and joined into one multi-resolution file so Finder picks the sharp one on a Retina screen.
swiftc -O scripts/make-dmg-background.swift -o "$WORK/make-dmg-background"
"$WORK/make-dmg-background" "$WORK/bg"
mkdir "$WORK/stage/.background"
tiffutil -cathidpicheck "$WORK/bg/background.png" "$WORK/bg/background-2x.png" -out "$WORK/stage/.background/background.tiff" >/dev/null
hdiutil create -volname "$APP_NAME" -srcfolder "$WORK/stage" -fs HFS+ -format UDRW -ov "$WORK/rw.dmg" >/dev/null
# Mounted in the Finder's view (no -nobrowse) so that Finder can lay the window out: 540 x 360 of content, icons 96 px, the app at
# (140,170) and Applications at (400,170). The window bounds are 22 pt taller than the content because they include the title bar.
# It is mounted where macOS mounts disk images (/Volumes), not at a folder of our own: Finder finds a volume by its name only there.
MNT="$(hdiutil attach "$WORK/rw.dmg" -noverify | awk -F'\t' 'END { print $NF }')"
VOL="$(basename "$MNT")"   # normally "$APP_NAME"; "$APP_NAME 1" when a disk image of that name is already mounted
if ! osascript <<OSA_EOF
tell application "Finder"
  tell disk "$VOL"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 740, 502}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 96
    set text size of opts to 13
    set background picture of opts to file ".background:background.tiff"
    set position of item "$APP_NAME.app" of container window to {140, 170}
    set position of item "Applications" of container window to {400, 170}
    update without registering applications
    delay 2
    close
  end tell
end tell
OSA_EOF
then
  echo "==> Warning: Finder could not lay out the disk image window (the image still works, with the default look)."
fi
sleep 2
cp assets/AppIcon.icns "$MNT/.VolumeIcon.icns"   # the Finder layout step above drops the one staged earlier (seen on macOS 26), so it is copied in again here
# Tell Finder the volume has its own icon (the same flag `SetFile -a C` sets, without needing the developer tools).
xattr -wx com.apple.FinderInfo "00 00 00 00 00 00 00 00 04 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00" "$MNT"
sync
hdiutil detach "$MNT" -quiet
rm -f "$DMG"
hdiutil convert "$WORK/rw.dmg" -format UDZO -imagekey zlib-level=9 -o "$DMG" >/dev/null

if [ -n "$SIGN_IDENTITY" ]; then
  echo "==> Signing the disk image"
  codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG"
  if [ "${NO_NOTARIZE:-0}" != 1 ] && [ -n "$NOTARY_PROFILE" ]; then
    if xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
      echo "==> Sending $DMG to Apple's notary service (profile: $NOTARY_PROFILE)"
      xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
      xcrun stapler staple "$DMG"
      xcrun stapler staple "$APP" || true
      spctl -a -t open --context context:primary-signature -v "$DMG"
      spctl -a -t exec -v "$APP"
      NOTARIZED="yes"
    else
      echo "==> Not notarizing: keychain profile '$NOTARY_PROFILE' was not found."
      echo "    Store one with: xcrun notarytool store-credentials \"$NOTARY_PROFILE\" --apple-id ... --team-id ..."
    fi
  else
    echo "==> Not notarizing (set NOTARY_PROFILE, and leave NO_NOTARIZE unset, to notarize)."
  fi
fi

(cd "$DIST" && shasum -a 256 "$(basename "$DMG")" > "$(basename "$DMG").sha256")
SIZE_BYTES="$(stat -f %z "$DMG")"

echo
echo "Disk image: $DMG ($((SIZE_BYTES / 1024)) KB)"
echo "SHA-256:    $(cut -d' ' -f1 "$DMG.sha256")"
echo "Version:    $VERSION (build $BUILD)"
echo "Archs:      $(lipo -archs "$APP/Contents/MacOS/$EXE_NAME")"
echo "Signature:  $SIGN_KIND"
echo "Notarized:  $NOTARIZED"
