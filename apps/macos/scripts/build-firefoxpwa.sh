#!/bin/bash
# Builds firefoxpwa (PWAsForFirefox, MPL-2.0) from its source for the Mac, universal (Apple silicon + Intel), for the inside of
# Calendar Desk.app (Contents/Helpers). Calendar Desk runs its Calendar window with it, so nobody needs Homebrew or Apple's
# command line tools to install Calendar Desk.
#
#   scripts/build-firefoxpwa.sh            builds once into .build/firefoxpwa-<version>/out (kept: later runs only check it)
#   scripts/build-firefoxpwa.sh --native   only this Mac's chip (faster; for scripts/install.sh)
#   scripts/build-firefoxpwa.sh --print    prints the folder of the finished build, building it first when needed
#
# Pinned: the release (version and SHA-256 of GitHub's source archive of its tag, the same file Homebrew's formula builds), the
# Rust compiler, the macOS version it targets, and every Rust library (Cargo.lock of the release, used with --locked).
# Build paths are removed from the program (--remap-path-prefix), so two builds of the same pins give the same program.
# Needs Rust's rustup (https://rustup.rs) and Apple's command line tools: only to build, never on the Mac of a person who
# installs Calendar Desk. RUSTUP_HOME and CARGO_HOME are honoured, so the toolchain can live in a folder of its own.
#
# One change to the source, in scripts/firefoxpwa-patches/ (published with this script, as MPL-2.0 asks for modified files):
# macos-shell-loader.patch writes the starter of a web app's Mac app file as a shell script instead of compiling it with swiftc,
# which needs Apple's command line tools (a Mac without them would show Apple's installer and the setup would fail).
#
# The output folder holds: firefoxpwa (the program), userchrome/ (its files for the Firefox profile and engine), LICENSE (MPL-2.0)
# and SOURCE.txt (where the source is: MPL-2.0 section 3.2 asks that people who get the program can find its source).
set -euo pipefail
cd "$(dirname "$0")/.."
REPO="$PWD"

FFPWA_VERSION="2.20.1"
FFPWA_SHA256="97ee2e61698f79629871b7eeca1d70c32ccfc68a49902b9ecd6da05b142bfe19"
FFPWA_URL="https://github.com/filips123/PWAsForFirefox/archive/refs/tags/v$FFPWA_VERSION.tar.gz"
RUST_TOOLCHAIN="1.100.1"
DEPLOYMENT_TARGET="13.0"   # the same as LSMinimumSystemVersion of the app
# Where firefoxpwa looks for its files and itself when nobody tells it (Calendar Desk always tells it, with FFPWA_SYSDATA and
# FFPWA_EXECUTABLES): the usual place of the app. Not FFPWA_STATIC_DIRS, so the variables still win for a copy elsewhere.
DEFAULT_APP="/Applications/Calendar Desk.app"

NATIVE=0; PRINT=0
for arg in "$@"; do
  case "$arg" in
    --native) NATIVE=1 ;;
    --print) PRINT=1 ;;
    -h|--help) sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unknown option: $arg (try --help)" >&2; exit 2 ;;
  esac
done

if [ "$NATIVE" = 1 ]; then
  case "$(uname -m)" in arm64) TARGETS=(aarch64-apple-darwin) ;; *) TARGETS=(x86_64-apple-darwin) ;; esac
  KIND="native-$(uname -m)"
else
  TARGETS=(aarch64-apple-darwin x86_64-apple-darwin)
  KIND="universal"
fi

ROOT="$PWD/.build/firefoxpwa-$FFPWA_VERSION"
OUT="$ROOT/out-$KIND"
STAMP="$OUT/.pins"
PATCH_SUM="$(cat scripts/firefoxpwa-patches/*.patch 2>/dev/null | shasum -a 256 | cut -c1-16)"
PINS="patches=$PATCH_SUM version=$FFPWA_VERSION sha256=$FFPWA_SHA256 rust=$RUST_TOOLCHAIN macos=$DEPLOYMENT_TARGET targets=${TARGETS[*]} app=$DEFAULT_APP link=-S"

say() { [ "$PRINT" = 1 ] && echo "$*" >&2 || echo "$*"; }

if [ -f "$STAMP" ] && [ "$(cat "$STAMP")" = "$PINS" ] && [ -x "$OUT/firefoxpwa" ] && [ -d "$OUT/userchrome" ]; then
  say "==> firefoxpwa $FFPWA_VERSION ($KIND) already built: $OUT"
  [ "$PRINT" = 1 ] && echo "$OUT"
  exit 0
fi

command -v rustup >/dev/null || { echo "Rust's rustup is missing (only needed to build firefoxpwa): see https://rustup.rs" >&2; exit 1; }
command -v cc >/dev/null || { echo "Apple's command line tools are missing (only needed to build):  xcode-select --install" >&2; exit 1; }

say "==> Rust $RUST_TOOLCHAIN for ${TARGETS[*]}"
rustup toolchain install "$RUST_TOOLCHAIN" --profile minimal --no-self-update >/dev/null 2>&1 || rustup toolchain install "$RUST_TOOLCHAIN" --profile minimal --no-self-update >&2
rustup target add --toolchain "$RUST_TOOLCHAIN" "${TARGETS[@]}" >/dev/null 2>&1 || rustup target add --toolchain "$RUST_TOOLCHAIN" "${TARGETS[@]}" >&2

mkdir -p "$ROOT"
TARBALL="$ROOT/v$FFPWA_VERSION.tar.gz"
if [ ! -f "$TARBALL" ] || [ "$(shasum -a 256 "$TARBALL" | cut -d' ' -f1)" != "$FFPWA_SHA256" ]; then
  say "==> Downloading the source of firefoxpwa $FFPWA_VERSION"
  rm -f "$TARBALL"
  curl -fsSL --retry 5 --connect-timeout 20 -o "$TARBALL.part" "$FFPWA_URL"
  mv "$TARBALL.part" "$TARBALL"
fi
GOT="$(shasum -a 256 "$TARBALL" | cut -d' ' -f1)"
[ "$GOT" = "$FFPWA_SHA256" ] || { rm -f "$TARBALL"; echo "The source archive does not match its pinned SHA-256 (got $GOT); stopped." >&2; exit 1; }
say "    SHA-256 matches the pin"

SRC="$ROOT/src"
rm -rf "$SRC"; mkdir -p "$SRC"
tar -xzf "$TARBALL" -C "$SRC" --strip-components 1
cd "$SRC/native"
# What Homebrew's packages/brew/configure.sh does for the version: the release's own number in the program and in the web app code
sed -i '' -e "s/^version = \"0.0.0\"/version = \"$FFPWA_VERSION\"/" Cargo.toml
awk -v v="$FFPWA_VERSION" 'BEGIN{p=0} /^name = "firefoxpwa"$/ {p=1} p && /^version = "0.0.0"$/ {print "version = \"" v "\""; p=0; next} {print}' Cargo.lock > Cargo.lock.new && mv Cargo.lock.new Cargo.lock
sed -i '' -e "s/DISTRIBUTION_VERSION = '0.0.0'/DISTRIBUTION_VERSION = '$FFPWA_VERSION'/" userchrome/profile/chrome/pwa/chrome.sys.mjs
PATCHES=()
for p in "$REPO"/scripts/firefoxpwa-patches/*.patch; do
  [ -f "$p" ] || continue
  (cd "$SRC" && patch -p1 --forward --quiet < "$p") || { echo "The patch $(basename "$p") does not apply" >&2; exit 1; }
  PATCHES+=("$(basename "$p") ($(shasum -a 256 "$p" | cut -c1-12))")
done
grep -q "DISTRIBUTION_VERSION = '$FFPWA_VERSION'" userchrome/profile/chrome/pwa/chrome.sys.mjs || { echo "Could not set the version in the web app code" >&2; exit 1; }

export MACOSX_DEPLOYMENT_TARGET="$DEPLOYMENT_TARGET"
export SOURCE_DATE_EPOCH=0
export CARGO_INCREMENTAL=0
export FFPWA_SYSDATA="$DEFAULT_APP/Contents/Resources/firefoxpwa" FFPWA_EXECUTABLES="$DEFAULT_APP/Contents/Helpers"
CARGO_HOME_PATH="${CARGO_HOME:-$HOME/.cargo}"
# -Wl,-S: no debug map in the program; it held the paths of temporary files, which made the linker's build UUID differ every time
# CARGO_ENCODED_RUSTFLAGS (fields split by 0x1f, not spaces): folders with spaces in their names still work
unset RUSTFLAGS
US=$'\x1f'
CARGO_ENCODED_RUSTFLAGS="--remap-path-prefix=$SRC=/firefoxpwa${US}--remap-path-prefix=$CARGO_HOME_PATH=/cargo${US}-C${US}strip=symbols${US}-C${US}link-arg=-Wl,-S"
export CARGO_ENCODED_RUSTFLAGS
THINS=()
for t in "${TARGETS[@]}"; do
  say "==> Building firefoxpwa for $t (a few minutes the first time)"
  cargo "+$RUST_TOOLCHAIN" build --release --locked --bin firefoxpwa --target "$t" >&2
  THINS+=("$SRC/native/target/$t/release/firefoxpwa")
done

rm -rf "$OUT"; mkdir -p "$OUT"
if [ ${#THINS[@]} -gt 1 ]; then lipo -create "${THINS[@]}" -output "$OUT/firefoxpwa"; else cp "${THINS[0]}" "$OUT/firefoxpwa"; fi
chmod 755 "$OUT/firefoxpwa"
cp -R userchrome "$OUT/userchrome"
cp LICENSE "$OUT/LICENSE"
cat > "$OUT/SOURCE.txt" <<EOF
firefoxpwa $FFPWA_VERSION (PWAsForFirefox), by filips and its contributors, under the Mozilla Public License 2.0 (LICENSE here).
Built from its source with the version number written in (as its Homebrew package does) and one change for Calendar Desk:
${PATCHES[*]:-no patch}. The patch is in Calendar Desk's source, apps/macos/scripts/firefoxpwa-patches/ (MPL-2.0, like the file it changes):
https://github.com/manlybeachlabs/calendar-desk/tree/main/apps/macos/scripts/firefoxpwa-patches
Source: $FFPWA_URL
SHA-256: $FFPWA_SHA256
Project: https://github.com/filips123/PWAsForFirefox
Built by Calendar Desk's apps/macos/scripts/build-firefoxpwa.sh with Rust $RUST_TOOLCHAIN for macOS $DEPLOYMENT_TARGET and later (${TARGETS[*]}),
with its default folders set to "$DEFAULT_APP" (Calendar Desk gives the real ones when it starts it).
EOF
"$OUT/firefoxpwa" --version >/dev/null 2>&1 || { echo "The built firefoxpwa does not run here" >&2; exit 1; }
echo "$PINS" > "$STAMP"
say "==> firefoxpwa $FFPWA_VERSION ($KIND): $OUT ($(lipo -archs "$OUT/firefoxpwa"); $(du -sh "$OUT" | cut -f1))"
[ "$PRINT" = 1 ] && echo "$OUT"
exit 0
