#!/bin/bash
# Builds CalendarDesk-<version>-windows-<arch>.msi: a self-contained publish of the app for that CPU, packed by WiX into one per-user
# installer (no admin rights). <arch> is x64 (default) or arm64; both build on an x64 Windows computer (.NET and WiX cross-build).
#   apps/windows/installer/build.sh [version] [wix.exe]        env: ARCH (x64 or arm64)
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=${1:-$(tr -d "[:space:]" < ../../VERSION)}
WIX=${2:-wix}
ARCH=${ARCH:-x64}
case "$ARCH" in x64|arm64) ;; *) echo "ARCH must be x64 or arm64, not $ARCH" >&2; exit 2 ;; esac
PUB=$(pwd -W 2>/dev/null || pwd)/artifacts/publish-$ARCH
rm -rf "$PUB"; mkdir -p artifacts
dotnet publish CalendarDesk.Windows -c Release -r "win-$ARCH" --self-contained true -p:PublishReadyToRun=false -p:DebugType=none -p:Version="$VERSION" -o "$PUB"
"$WIX" extension add -g WixToolset.Util.wixext/5.0.2 || true
"$WIX" build installer/Package.wxs -arch "$ARCH" -ext WixToolset.Util.wixext -d Source="$PUB" -d Version="$VERSION" -o "artifacts/CalendarDesk-$VERSION-windows-$ARCH.msi"
ls -la "artifacts/CalendarDesk-$VERSION-windows-$ARCH.msi"
