#!/bin/bash
# Build CalendarDesk-<version>-linux-x86_64.deb from platforms/linux (NativeAOT binary; needs the .NET 8 SDK, clang and zlib1g-dev).
# usage: packaging/build-deb.sh [out-dir]       env: DOTNET (path to dotnet), VERSION
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); root=$(cd "$here/.." && pwd)
out=${1:-$root/out}; version=${VERSION:-$(tr -d '[:space:]' < "$root/../../VERSION")}
dotnet=${DOTNET:-$(command -v dotnet || echo "$HOME/.dotnet/dotnet")}
stage=$(mktemp -d); trap 'rm -rf "$stage"' EXIT
pub="$stage/publish"; pkg="$stage/pkg"
"$dotnet" publish "$root/src/CalendarDesk.Linux.csproj" -c Release -r linux-x64 -p:PublishAot=true -p:DebugType=none -p:Version="${version%%+*}" -o "$pub" >/dev/null
install -Dm755 "$pub/calendar-desk" "$pkg/usr/bin/calendar-desk"
install -Dm644 "$root/data/com.manlybeachlabs.CalendarDesk.desktop" "$pkg/usr/share/applications/com.manlybeachlabs.CalendarDesk.desktop"
for f in "$root"/data/icons/hicolor/*/apps/*.svg; do
  rel=${f#"$root"/data/icons/}; install -Dm644 "$f" "$pkg/usr/share/icons/$rel"
done
install -Dm644 "$here/copyright" "$pkg/usr/share/doc/calendar-desk/copyright"
install -Dm755 "$here/calendar-desk-uninstall-user-data" "$pkg/usr/lib/calendar-desk/uninstall-user-data"
mkdir -p "$pkg/DEBIAN"
size=$(du -sk "$pkg" | cut -f1)
sed -e "s/@VERSION@/$version/" -e "s/@SIZE@/$size/" "$here/control" > "$pkg/DEBIAN/control"
install -m755 "$here/postinst" "$here/prerm" "$here/postrm" "$pkg/DEBIAN/"
mkdir -p "$out"
fakeroot dpkg-deb --build --root-owner-group "$pkg" "$out/CalendarDesk-${version}-linux-x86_64.deb" >/dev/null
echo "$out/CalendarDesk-${version}-linux-x86_64.deb"
