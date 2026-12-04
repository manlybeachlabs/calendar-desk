#!/bin/bash
# Build CalendarDesk-<version>-linux-<arch>.rpm (Fedora 41 and 42, openSUSE Tumbleweed; its dependencies are library names both use).
# The app is built here (NativeAOT, as for the .deb); rpmbuild runs in a throw-away Fedora container, so nothing is installed on this
# computer. Needs docker (or podman: RPM_ENGINE=podman) and the .NET 8 SDK.
# usage: packaging/build-rpm.sh [out-dir]       env: ARCH (x86_64 default, or aarch64), DOTNET, VERSION, RPM_ENGINE
set -euo pipefail
. "$(dirname "$0")/common.sh"
out=${1:-$root/out}; engine=${RPM_ENGINE:-docker}
stage=$(mktemp -d); trap 'rm -rf "$stage"' EXIT
pub="$stage/publish"; tree="$stage/tree"
cd_publish "$pub"
cd_stage "$tree" "$pub" /usr
install -Dm755 "$here/calendar-desk-uninstall-user-data" "$tree/usr/lib/calendar-desk/uninstall-user-data"
sed -e "s/@VERSION@/$version/" -e "s#@STAGE@#/stage/tree#" -e "s/@ARCH@/$arch/" "$here/calendar-desk.spec" > "$stage/calendar-desk.spec"
mkdir -p "$out" "$stage/rpms"
# the files are already built: rpmbuild only packs them, so an x86_64 Fedora packs the aarch64 package too (--target)
"$engine" run --rm --platform linux/amd64 -e OWNER="$(id -u):$(id -g)" -e ARCH="$arch" -v "$stage:/stage" fedora:40 bash -c 'trap "chown -R $OWNER /stage" EXIT; dnf -y -q install rpm-build >/dev/null && rpmbuild -bb --target "$ARCH" --define "_topdir /stage/rpmtop" --define "_rpmdir /stage/rpms" /stage/calendar-desk.spec >/stage/rpmbuild.log 2>&1 || { cat /stage/rpmbuild.log; exit 1; }'
cp "$stage"/rpms/"$arch"/calendar-desk-*."$arch".rpm "$out/CalendarDesk-${version}-linux-${arch}.rpm"
echo "$out/CalendarDesk-${version}-linux-${arch}.rpm"
