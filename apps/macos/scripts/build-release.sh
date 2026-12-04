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
# Notarizing (Apple checks the app, so macOS opens it without a warning) happens only when SIGN_IDENTITY is set, NO_NOTARIZE
# is not 1, and Apple's notary service has credentials, either an App Store Connect API key (what the release scripts of the ops
# repo read from 1Password into a private temporary file):
#   SIGN_IDENTITY="..." NOTARY_KEY=/path/AuthKey.p8 NOTARY_KEY_ID=... NOTARY_ISSUER=... scripts/build-release.sh
# or a profile stored with `xcrun notarytool store-credentials` (NOTARY_KEYCHAIN names a keychain other than the login one):
#   SIGN_IDENTITY="..." NOTARY_PROFILE="my-notary-profile" scripts/build-release.sh
# SIGN_KEYCHAIN names the keychain that holds the identity (the ops repo's temporary keychain, one per run): every signing codesign
# call then passes --keychain, so the identity is looked up only there. codesign still builds the certificate chain from the
# keychain search list, so the ops scripts keep their keychain in that list for the whole run (and leave other runs' entries alone).
# firefoxpwa (MPL-2.0) is built from its pinned source by scripts/build-firefoxpwa.sh (needs Rust's rustup, only to build) and goes
# into the app: the program in Contents/Helpers, its files, license and source note in Contents/Resources/firefoxpwa.
# FIREFOXPWA_DIR=<folder> uses a build made before (the output folder of that script) instead.
# The order: sign the nested firefoxpwa, then the app (inside out; hardened runtime, secure timestamp, never --deep), notarize and
# staple the app (so it opens with no network), then the disk image: sign, notarize, staple, spctl.
# The identity's name is never printed. See docs/releasing.md for the whole release routine.
#
# Updates (Sparkle 2, embedded in Contents/Frameworks and signed inside out): Info.plist gets the feed address (the constant
# UpdateFeed.releaseURL in Sources/CalendarDesk/Updates.swift) and the public key of the update key (assets/sparkle-public-key.txt).
# Test builds only (never a release: release/sign-release.sh clears them and checks the result) may change them:
#   CD_VERSION / CD_BUILD     the version and build number      CD_BUNDLE_ID   another bundle identifier (a throw-away install)
#   CD_APP_NAME               another app name (with CD_BUNDLE_ID: a test copy hands the passkey engine over only to itself)
#   CD_UPDATE_FEED            another feed (http://127.0.0.1:<port>/appcast.xml adds the local-network exception)
#   CD_SPARKLE_PUBLIC_KEY     a test key's public half          CD_TEST_ENV    "NEXTCAL_HOME=/x;NEXTCAL_PWA_DIR=/y": scratch folders
#                                                               the app sets for itself (only with another bundle identifier)
set -euo pipefail
cd "$(dirname "$0")/.."   # apps/macos, the Swift package root
ROOT="$(cd ../.. && pwd)"   # the repo root: VERSION, THIRD-PARTY-NOTICES.md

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

VERSION="${CD_VERSION:-$(tr -d '[:space:]' < "$ROOT/VERSION")}"
BUILD="${CD_BUILD:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}"
RELEASE_BUNDLE_ID="com.manlybeachlabs.calendar"
BUNDLE_ID="${CD_BUNDLE_ID:-$RELEASE_BUNDLE_ID}"   # CD_BUNDLE_ID / CD_APP_NAME: a test copy that must not reach the installed one
APP_NAME="${CD_APP_NAME:-Calendar Desk}"
EXE_NAME="CalendarDesk"        # the program inside the app: no space, so scripts and process lists need no quoting
SIGN_IDENTITY="${SIGN_IDENTITY:-}"
NOTARY_PROFILE="${NOTARY_PROFILE:-}"
NOTARY_KEYCHAIN="${NOTARY_KEYCHAIN:-}"
SIGN_KEYCHAIN="${SIGN_KEYCHAIN:-}"
NOTARY_KEY="${NOTARY_KEY:-}"; NOTARY_KEY_ID="${NOTARY_KEY_ID:-}"; NOTARY_ISSUER="${NOTARY_ISSUER:-}"
DIST="dist"
APP="$DIST/$APP_NAME.app"
DMG="$DIST/CalendarDesk-$VERSION.dmg"   # no spaces: easy download URLs

[ -f assets/AppIcon.icns ] || scripts/make-icon.sh

# --- updates: the feed and the key (see the header) ---------------------------------------------------------------------------------------
SPARKLE_PLACEHOLDER_KEY="AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="   # 32 zero bytes: no signature matches it (Updates.swift)
FEED_URL="${CD_UPDATE_FEED:-$(sed -n 's/^ *static let releaseURL = "\(.*\)"$/\1/p' Sources/CalendarDesk/Updates.swift)}"
[ -n "$FEED_URL" ] || { echo "No feed address: UpdateFeed.releaseURL is not found in Sources/CalendarDesk/Updates.swift"; exit 1; }
ED_KEY="${CD_SPARKLE_PUBLIC_KEY:-$(grep -v '^#' assets/sparkle-public-key.txt | tr -d '[:space:]')}"
[ -n "$ED_KEY" ] || { echo "assets/sparkle-public-key.txt holds no key"; exit 1; }
if [ "$ED_KEY" = "$SPARKLE_PLACEHOLDER_KEY" ]; then
  echo "==> Note: the update key is the placeholder: this build never updates itself (assets/sparkle-public-key.txt)"
fi
if [ -n "${CD_TEST_ENV:-}" ] && [ "$BUNDLE_ID" = "$RELEASE_BUNDLE_ID" ]; then
  echo "CD_TEST_ENV needs CD_BUNDLE_ID (a test build never carries scratch folders under the release identifier)"; exit 1
fi

echo "==> Building $APP_NAME $VERSION (build $BUILD)"
if [ "$NATIVE" = 1 ]; then
  ARCH_FLAGS=()
else
  ARCH_FLAGS=(--arch arm64 --arch x86_64)
fi
swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}
BIN_DIR="$(swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)"
BIN="$(swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)/$EXE_NAME"
[ -x "$BIN" ] || { echo "Build output not found: $BIN"; exit 1; }

echo "==> Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$EXE_NAME"
# firefoxpwa, so a new install needs neither Homebrew nor Apple's command line tools (see scripts/build-firefoxpwa.sh)
if [ -z "${FIREFOXPWA_DIR:-}" ]; then
  if [ "$NATIVE" = 1 ]; then FIREFOXPWA_DIR="$(scripts/build-firefoxpwa.sh --native --print)"; else FIREFOXPWA_DIR="$(scripts/build-firefoxpwa.sh --print)"; fi
fi
[ -x "$FIREFOXPWA_DIR/firefoxpwa" ] && [ -d "$FIREFOXPWA_DIR/userchrome" ] || { echo "No firefoxpwa build in $FIREFOXPWA_DIR"; exit 1; }
# only a build of scripts/build-firefoxpwa.sh (its pins file, our patch in): another firefoxpwa (Homebrew's) compiles its starter
# with swiftc, which a Mac without Apple's command line tools does not have
[ -f "$FIREFOXPWA_DIR/.pins" ] || { echo "$FIREFOXPWA_DIR is not an output of scripts/build-firefoxpwa.sh"; exit 1; }
# grep -c reads all of it (grep -q would stop early, and under pipefail the check could then miss)
if [ "$(strings "$FIREFOXPWA_DIR/firefoxpwa" | grep -c 'swiftc')" != 0 ]; then echo "This firefoxpwa still compiles with swiftc (unpatched); stopped"; exit 1; fi
if [ "$NATIVE" = 0 ]; then
  for a in arm64 x86_64; do lipo "$FIREFOXPWA_DIR/firefoxpwa" -verify_arch "$a" || { echo "firefoxpwa is not universal (no $a)"; exit 1; }; done
fi
mkdir -p "$APP/Contents/Helpers" "$APP/Contents/Resources/firefoxpwa"
cp "$FIREFOXPWA_DIR/firefoxpwa" "$APP/Contents/Helpers/firefoxpwa"
cp -R "$FIREFOXPWA_DIR/userchrome" "$APP/Contents/Resources/firefoxpwa/userchrome"
cp "$FIREFOXPWA_DIR/LICENSE" "$APP/Contents/Resources/firefoxpwa/LICENSE"
cp "$FIREFOXPWA_DIR/SOURCE.txt" "$APP/Contents/Resources/firefoxpwa/SOURCE.txt"
chmod 755 "$APP/Contents/Helpers/firefoxpwa"
# Sparkle 2 (MIT): the updater framework, from the pinned package. The app is not sandboxed, so Sparkle's XPC services (for
# sandboxed apps) are left out: nested code that would never run.
SPARKLE_SRC="$BIN_DIR/Sparkle.framework"
[ -d "$SPARKLE_SRC" ] || SPARKLE_SRC="$(find -L .build/artifacts -type d -name Sparkle.framework -path '*macos-arm64_x86_64*' 2>/dev/null | head -1)"
[ -d "$SPARKLE_SRC" ] || { echo "Sparkle.framework is not found: swift build fetches it with the package (Package.swift)"; exit 1; }
mkdir -p "$APP/Contents/Frameworks"
ditto "$SPARKLE_SRC" "$APP/Contents/Frameworks/Sparkle.framework"
rm -rf "$APP/Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices" "$APP/Contents/Frameworks/Sparkle.framework/XPCServices"
cp assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp "$ROOT/THIRD-PARTY-NOTICES.md" "$APP/Contents/Resources/THIRD-PARTY-NOTICES.md"   # the BSD-2 notice of the Homebrew lines the setup script uses
cp .build/artifacts/sparkle/Sparkle/LICENSE "$APP/Contents/Resources/Sparkle-LICENSE.txt"   # Sparkle's licence, unchanged (THIRD-PARTY-NOTICES.md)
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
  <key>LSRequiresNativeExecution</key><true/>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSHumanReadableCopyright</key><string>© 2026 Manly Beach Labs</string>
</dict></plist>
PLIST_EOF
PB=/usr/libexec/PlistBuddy
# Updates: checked once a day (on by default, the person can switch it off), never installed without the person's Install
# Update, no system profile, a signed feed required, the update's signature checked before it is opened.
"$PB" -c "Add :SUFeedURL string $FEED_URL" -c "Add :SUPublicEDKey string $ED_KEY" \
  -c "Add :SUEnableAutomaticChecks bool true" -c "Add :SUScheduledCheckInterval integer 86400" \
  -c "Add :SUAutomaticallyUpdate bool false" -c "Add :SUAllowsAutomaticUpdates bool false" \
  -c "Add :SUEnableSystemProfiling bool false" -c "Add :SURequireSignedFeed bool true" \
  -c "Add :SUVerifyUpdateBeforeExtraction bool true" "$APP/Contents/Info.plist"
case "$FEED_URL" in
  http://127.0.0.1[:/]*|http://localhost[:/]*) "$PB" -c "Add :NSAppTransportSecurity dict" -c "Add :NSAppTransportSecurity:NSAllowsLocalNetworking bool true" "$APP/Contents/Info.plist" ;;
  https://*) ;;
  *) echo "The feed must be https (or http://127.0.0.1 for a test build): $FEED_URL"; exit 1 ;;
esac
if [ -n "${CD_TEST_ENV:-}" ]; then
  "$PB" -c "Add :CDTestEnvironment dict" "$APP/Contents/Info.plist"
  IFS=';' read -r -a TEST_PAIRS <<< "$CD_TEST_ENV"
  for pair in "${TEST_PAIRS[@]}"; do
    case "$pair" in NEXTCAL_*=*) "$PB" -c "Add :CDTestEnvironment:${pair%%=*} string ${pair#*=}" "$APP/Contents/Info.plist" ;;
                    *) echo "CD_TEST_ENV: \"$pair\" is not NEXTCAL_<name>=<value>"; exit 1 ;; esac
  done
fi
echo "==> Updates: feed $FEED_URL"
plutil -lint "$APP/Contents/Info.plist" >/dev/null
chmod +x "$APP/Contents/MacOS/$EXE_NAME"

# --- notary credentials: an API key, else a keychain profile; none: no notarizing -----------------------------------------------------
NOTARY_ARGS=()
if [ -n "$NOTARY_KEY" ] && [ -n "$NOTARY_KEY_ID" ] && [ -n "$NOTARY_ISSUER" ]; then
  [ -f "$NOTARY_KEY" ] || { echo "NOTARY_KEY does not name a file"; exit 1; }
  NOTARY_ARGS=(--key "$NOTARY_KEY" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER"); NOTARY_KIND="API key"
elif [ -n "$NOTARY_PROFILE" ]; then
  NOTARY_ARGS=(--keychain-profile "$NOTARY_PROFILE"); NOTARY_KIND="keychain profile"
  [ -n "$NOTARY_KEYCHAIN" ] && NOTARY_ARGS+=(--keychain "$NOTARY_KEYCHAIN")
fi
WILL_NOTARIZE=0
if [ -n "$SIGN_IDENTITY" ] && [ "$SIGN_IDENTITY" != "-" ] && [ "${NO_NOTARIZE:-0}" != 1 ] && [ ${#NOTARY_ARGS[@]} -gt 0 ]; then
  # checked before the slow steps: a read-only call to Apple with these credentials
  xcrun notarytool history "${NOTARY_ARGS[@]}" >/dev/null 2>&1 || { echo "Apple's notary service does not accept these credentials ($NOTARY_KIND)"; exit 1; }
  WILL_NOTARIZE=1
fi
# notarize <file> <label>: submit, wait; Apple's log beside the file when the answer is not Accepted
notarize() {
  local file="$1" label="$2" out id status
  echo "==> Sending $label to Apple's notary service ($NOTARY_KIND)"
  out="$(xcrun notarytool submit "$file" "${NOTARY_ARGS[@]}" --wait --timeout 45m --output-format json)" || { echo "$out"; echo "notarytool failed for $label"; exit 1; }
  id="$(printf '%s' "$out" | plutil -extract id raw -o - - 2>/dev/null || true)"
  status="$(printf '%s' "$out" | plutil -extract status raw -o - - 2>/dev/null || true)"
  if [ "$status" != "Accepted" ]; then
    [ -n "$id" ] && xcrun notarytool log "$id" "${NOTARY_ARGS[@]}" > "$DIST/notary-log-$label.json" 2>&1 || true
    echo "Apple did not accept $label (status: ${status:-unknown}); its log: $DIST/notary-log-$label.json"; exit 1
  fi
  echo "    accepted ($label, submission $id)"
  printf '%s\t%s\n' "$label" "$id" >> "$DIST/notary-submissions.txt"
}

if [ -n "$SIGN_IDENTITY" ] && [ "$SIGN_IDENTITY" != "-" ]; then
  SIGN_KIND="Developer ID"
  echo "==> Signing firefoxpwa, Sparkle and the app with the Developer ID identity (found; its name is not printed)"
  SIGN=(codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY")
  if [ -n "$SIGN_KEYCHAIN" ]; then SIGN+=(--keychain "$SIGN_KEYCHAIN"); fi   # the release's own temporary keychain, never the search list
else
  SIGN_KIND="ad-hoc"
  echo "==> Signing firefoxpwa, Sparkle and the app ad-hoc (set SIGN_IDENTITY to use a Developer ID)"
  # No hardened runtime here: its library validation accepts only frameworks of the app's own team, and an ad-hoc signature
  # has no team, so the app would refuse its own Sparkle.framework at launch. The Developer ID build above keeps the hardened
  # runtime (one team for the app and the framework, as notarization requires).
  SIGN=(codesign --force --sign -)
fi
# Inside out, never --deep: firefoxpwa, Sparkle's installer and its updater app, then the framework, then the app.
"${SIGN[@]}" --identifier "$BUNDLE_ID.firefoxpwa" "$APP/Contents/Helpers/firefoxpwa"
SPK="$APP/Contents/Frameworks/Sparkle.framework"
"${SIGN[@]}" "$SPK/Versions/B/Autoupdate"
"${SIGN[@]}" "$SPK/Versions/B/Updater.app"
"${SIGN[@]}" "$SPK"
"${SIGN[@]}" "$APP"
codesign --verify --strict --verbose=2 "$APP/Contents/Helpers/firefoxpwa"
codesign --verify --deep --strict --verbose=2 "$APP"   # --deep only to verify: everything nested must be sealed and valid too

NOTARIZED="no"
rm -f "$DIST/notary-submissions.txt" "$DIST"/notary-log-*.json
if [ "$WILL_NOTARIZE" = 1 ]; then
  # the app first, stapled, so the copy inside the disk image opens with no network too
  ditto -c -k --keepParent "$APP" "$DIST/app-for-notary.zip"
  notarize "$DIST/app-for-notary.zip" app
  rm -f "$DIST/app-for-notary.zip"
  xcrun stapler staple "$APP"
  xcrun stapler validate "$APP"
fi
if [ "$APP_ONLY" = 1 ]; then
  echo
  echo "App:       $APP"
  echo "Version:   $VERSION (build $BUILD)"
  echo "Archs:     $(lipo -archs "$APP/Contents/MacOS/$EXE_NAME") (firefoxpwa: $(lipo -archs "$APP/Contents/Helpers/firefoxpwa"))"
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
# Finder may need a few seconds to see a volume that was just mounted (seen on macOS 27: "Can't get disk")
for _ in $(seq 1 20); do osascript -e "tell application \"Finder\" to exists disk \"$VOL\"" 2>/dev/null | grep -q true && break; sleep 0.5; done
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

if [ -n "$SIGN_IDENTITY" ] && [ "$SIGN_IDENTITY" != "-" ]; then
  echo "==> Signing the disk image"
  codesign --force --timestamp --sign "$SIGN_IDENTITY" ${SIGN_KEYCHAIN:+--keychain "$SIGN_KEYCHAIN"} "$DMG"
  if [ "$WILL_NOTARIZE" = 1 ]; then
    notarize "$DMG" dmg
    xcrun stapler staple "$DMG"
    xcrun stapler validate "$DMG"
    spctl -a -vv -t open --context context:primary-signature "$DMG" || { echo "spctl does not accept the disk image"; exit 1; }
    spctl -a -vv -t exec "$APP" || { echo "spctl does not accept the app"; exit 1; }
    NOTARIZED="yes"
  else
    echo "==> Not notarizing (no notary credentials, or NO_NOTARIZE=1): macOS will warn on the first open."
  fi
fi

(cd "$DIST" && shasum -a 256 "$(basename "$DMG")" > "$(basename "$DMG").sha256")
SIZE_BYTES="$(stat -f %z "$DMG")"

echo
echo "Disk image: $DMG ($((SIZE_BYTES / 1024)) KB)"
echo "SHA-256:    $(cut -d' ' -f1 "$DMG.sha256")"
echo "Version:    $VERSION (build $BUILD)"
echo "Archs:      $(lipo -archs "$APP/Contents/MacOS/$EXE_NAME") (firefoxpwa: $(lipo -archs "$APP/Contents/Helpers/firefoxpwa"))"
echo "Signature:  $SIGN_KIND"
echo "Notarized:  $NOTARIZED"
