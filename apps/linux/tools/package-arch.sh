#!/bin/bash
# Checks that a Linux package is for the CPU its name says, without installing it: the package's own architecture field (.deb:
# Architecture, .rpm: ARCH) and the ELF machine of calendar-desk inside it. Prints key=value lines, the last one result=pass|fail.
#   apps/linux/tools/package-arch.sh <CalendarDesk-<v>-linux-<x86_64|aarch64>.{deb,rpm,tar.gz}>
# The .rpm is read in a throw-away fedora:40 container (rpm is not needed on this computer).
set -u
f=$(cd "$(dirname "$1")" && pwd)/$(basename "$1"); name=$(basename "$f"); docker=${DOCKER:-docker}
case "$name" in *-linux-x86_64.*) want=x86_64; deb_want=amd64; elf="x86-64" ;; *-linux-aarch64.*) want=aarch64; deb_want=arm64; elf="ARM aarch64" ;;
  *) echo "result=fail"; echo "problem=the name does not say x86_64 or aarch64" ; exit 1 ;; esac
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT; field=""
case "$name" in
  *.deb) field=$(dpkg-deb -f "$f" Architecture); dpkg-deb -x "$f" "$t/x"; bin="$t/x/usr/bin/calendar-desk"; okfield=$deb_want ;;
  *.rpm) field=$("$docker" run --rm --platform linux/amd64 -e OWNER="$(id -u):$(id -g)" -v "$f:/p.rpm:ro" -v "$t:/out" fedora:40 bash -c \
           'rpm -qp --qf "%{ARCH}" /p.rpm 2>/dev/null; cd /out && rpm2cpio /p.rpm | cpio -idm --quiet ./usr/bin/calendar-desk; chown -R $OWNER /out')
         bin="$t/usr/bin/calendar-desk"; okfield=$want ;;
  *.tar.gz) tar -xzf "$f" -C "$t"; bin=$(ls "$t"/calendar-desk-*/bin/calendar-desk 2>/dev/null | head -1); field=$want; okfield=$want ;;
  *) echo "result=fail"; exit 1 ;;
esac
echo "package_arch=$field"
m=$(file -b "${bin:-/nonexistent}" 2>/dev/null | cut -d, -f1-2); echo "binary=$m"
if [ "$field" = "$okfield" ] && file -b "${bin:-/nonexistent}" | grep -q "$elf"; then echo "result=pass"; else echo "result=fail"; exit 1; fi
