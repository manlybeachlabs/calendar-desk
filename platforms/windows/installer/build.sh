#!/bin/bash
# Builds CalendarDesk-<version>-windows-x64.msi: a self-contained publish of the app, packed by WiX into one per-user installer (no admin rights).
#   platforms/windows/installer/build.sh [version] [wix.exe]
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=${1:-$(tr -d "[:space:]" < ../../VERSION)}
WIX=${2:-wix}
PUB=$(pwd -W 2>/dev/null || pwd)/artifacts/publish
rm -rf "$PUB"; mkdir -p artifacts
dotnet publish CalendarDesk.Windows -c Release -r win-x64 --self-contained true -p:PublishReadyToRun=false -p:DebugType=none -p:Version="$VERSION" -o "$PUB"
"$WIX" extension add -g WixToolset.Util.wixext/5.0.2 || true
"$WIX" build installer/Package.wxs -arch x64 -ext WixToolset.Util.wixext -d Source="$PUB" -d Version="$VERSION" -o "artifacts/CalendarDesk-$VERSION-windows-x64.msi"
ls -la "artifacts/CalendarDesk-$VERSION-windows-x64.msi"
