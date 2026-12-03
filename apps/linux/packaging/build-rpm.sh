#!/bin/bash
# Build CalendarDesk-<version>-linux-x86_64.rpm (Fedora 40 and later). The app is built here (NativeAOT, as for the .deb); rpmbuild runs in a
# throw-away Fedora container, so nothing is installed on this computer. Needs docker (or podman: RPM_ENGINE=podman) and the .NET 8 SDK.
# usage: packaging/build-rpm.sh [out-dir]       env: DOTNET, VERSION, RPM_ENGINE
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); root=$(cd "$here/.." && pwd)
out=${1:-$root/out}; version=${VERSION:-$(tr -d '[:space:]' < "$root/../../VERSION")}
dotnet=${DOTNET:-$(command -v dotnet || echo "$HOME/.dotnet/dotnet")}; engine=${RPM_ENGINE:-docker}
stage=$(mktemp -d); trap 'rm -rf "$stage"' EXIT
pub="$stage/publish"; tree="$stage/tree"
"$dotnet" publish "$root/src/CalendarDesk.Linux.csproj" -c Release -r linux-x64 -p:PublishAot=true -p:DebugType=none -p:Version="$version" -o "$pub" >/dev/null
install -Dm755 "$pub/calendar-desk" "$tree/usr/bin/calendar-desk"
install -Dm644 "$root/data/com.manlybeachlabs.CalendarDesk.desktop" "$tree/usr/share/applications/com.manlybeachlabs.CalendarDesk.desktop"
for f in "$root"/data/icons/hicolor/*/apps/*.svg; do rel=${f#"$root"/data/icons/}; install -Dm644 "$f" "$tree/usr/share/icons/$rel"; done
install -Dm644 "$here/copyright" "$tree/usr/share/doc/calendar-desk/copyright"
install -Dm755 "$here/calendar-desk-uninstall-user-data" "$tree/usr/lib/calendar-desk/uninstall-user-data"
sed -e "s/@VERSION@/$version/" -e "s#@STAGE@#/stage/tree#" "$here/calendar-desk.spec" > "$stage/calendar-desk.spec"
mkdir -p "$out" "$stage/rpms"
"$engine" run --rm -e OWNER="$(id -u):$(id -g)" -v "$stage:/stage" fedora:40 bash -c 'trap "chown -R $OWNER /stage" EXIT; dnf -y -q install rpm-build >/dev/null && rpmbuild -bb --define "_topdir /stage/rpmtop" --define "_rpmdir /stage/rpms" /stage/calendar-desk.spec >/stage/rpmbuild.log 2>&1 || { cat /stage/rpmbuild.log; exit 1; }'
cp "$stage"/rpms/x86_64/calendar-desk-*.x86_64.rpm "$out/CalendarDesk-${version}-linux-x86_64.rpm"
echo "$out/CalendarDesk-${version}-linux-x86_64.rpm"
