#!/bin/bash
# Build CalendarDesk-<version>-linux-<arch>.deb (Ubuntu 24.04+, Debian 13, Linux Mint 22) from apps/linux: a NativeAOT binary; needs the
# .NET 8 SDK, clang and zlib1g-dev (for aarch64 on an x86_64 computer also lld and llvm-objcopy; see common.sh).
# usage: packaging/build-deb.sh [out-dir]       env: ARCH (x86_64 default, or aarch64), DOTNET, VERSION
set -euo pipefail
. "$(dirname "$0")/common.sh"
out=${1:-$root/out}
stage=$(mktemp -d); trap 'rm -rf "$stage"' EXIT
pub="$stage/publish"; pkg="$stage/pkg"
cd_publish "$pub"
cd_stage "$pkg" "$pub" /usr
install -Dm755 "$here/calendar-desk-uninstall-user-data" "$pkg/usr/lib/calendar-desk/uninstall-user-data"
mkdir -p "$pkg/DEBIAN"
size=$(du -sk "$pkg" | cut -f1)
sed -e "s/@VERSION@/$version/" -e "s/@SIZE@/$size/" -e "s/@ARCH@/$deb_arch/" "$here/control" > "$pkg/DEBIAN/control"
install -m755 "$here/postinst" "$here/prerm" "$here/postrm" "$pkg/DEBIAN/"
mkdir -p "$out"
fakeroot dpkg-deb --build --root-owner-group "$pkg" "$out/CalendarDesk-${version}-linux-${arch}.deb" >/dev/null
echo "$out/CalendarDesk-${version}-linux-${arch}.deb"
