#!/bin/bash
# Build CalendarDesk-<version>-linux-<arch>.tar.gz: Calendar Desk for any other Linux with glibc, GTK 4.10+ and libadwaita 1.4+ (Arch,
# Manjaro, EndeavourOS, Gentoo, Void, NixOS-free setups...). Unpack it and run ./install.sh (for this user, in ~/.local; no root) or
# sudo ./install.sh --system (in /usr/local). The installed uninstall.sh takes everything away again.
# usage: packaging/build-tarball.sh [out-dir]       env: ARCH (x86_64 default, or aarch64), DOTNET, VERSION
set -euo pipefail
. "$(dirname "$0")/common.sh"
out=${1:-$root/out}
stage=$(mktemp -d); trap 'rm -rf "$stage"' EXIT
pub="$stage/publish"; name="calendar-desk-${version}-${arch}"; tree="$stage/$name"
cd_publish "$pub"
cd_stage "$tree" "$pub" ""
install -m755 "$here/tarball/install.sh" "$here/tarball/uninstall.sh" "$tree/"
sed -e "s/@VERSION@/$version/" -e "s/@ARCH@/$arch/" "$here/tarball/README.txt" > "$tree/README.txt"
mkdir -p "$out"
tar -C "$stage" --owner=0 --group=0 --numeric-owner -czf "$out/CalendarDesk-${version}-linux-${arch}.tar.gz" "$name"
echo "$out/CalendarDesk-${version}-linux-${arch}.tar.gz"
