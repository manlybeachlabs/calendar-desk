#!/bin/bash
# Install, run (version only), remove and look for leftovers, for the .deb and the .rpm, each in a clean throw-away container.
# usage: [ONLY=rpm] tools/test-packages.sh <dir with CalendarDesk-*-linux-x86_64.deb/.rpm>      (docker; images are pulled when missing; nothing is installed on this computer)
set -u
d=$(cd "${1:?directory with the packages}" && pwd)
deb=$(ls "$d"/CalendarDesk-*-linux-x86_64.deb); rpm=$(ls "$d"/CalendarDesk-*-linux-x86_64.rpm)
leftovers='find /usr /etc /opt /var/lib -iname "*calendar-desk*" -o -iname "*com.manlybeachlabs.CalendarDesk*" 2>/dev/null | grep -v "^/var/lib/\(apt\|dpkg\|dnf\|rpm\)/" | head'
deb_test='export DEBIAN_FRONTEND=noninteractive; apt-get update -qq >/dev/null 2>&1; apt-get install -y -qq /pkg/*.deb >/tmp/install.log 2>&1; rc=$?; echo "install exit $rc"; if [ $rc -ne 0 ]; then grep -i "depends\|unmet\|not installable\|E:" /tmp/install.log | head -5; exit 0; fi
 echo "version: $(calendar-desk --version)"; dpkg -s calendar-desk | grep -E "^(Status|Version|Depends)"; ldd /usr/bin/calendar-desk | grep -c "not found" | sed "s/^/missing libs at link time: /"
 useradd -m tester; runuser -u tester -- env HOME=/home/tester sh -c "mkdir -p ~/.config/calendar-desk ~/.config/autostart; echo {} > ~/.config/calendar-desk/settings.json; echo x > ~/.config/autostart/calendar-desk.desktop"
 apt-get remove -y -qq calendar-desk >/dev/null 2>&1; echo "remove exit $?"; echo "leftovers in system dirs:"; '"$leftovers"'; echo "user files left: $(ls ~tester/.config/calendar-desk ~tester/.config/autostart 2>&1 | tr "\n" " ")"'
rpm_test='dnf -y -q install /pkg/*.rpm >/tmp/install.log 2>&1; rc=$?; echo "install exit $rc"; if [ $rc -ne 0 ]; then tail -5 /tmp/install.log; exit 0; fi
 echo "version: $(calendar-desk --version)"; rpm -qi calendar-desk | grep -E "^(Name|Version)"; rpm -qR calendar-desk | grep -v "^rpmlib" | tr "\n" ";"; echo; ldd /usr/bin/calendar-desk | grep -c "not found" | sed "s/^/missing libs at link time: /"
 useradd -m tester; runuser -u tester -- env HOME=/home/tester sh -c "mkdir -p ~/.config/calendar-desk ~/.config/autostart; echo {} > ~/.config/calendar-desk/settings.json; echo x > ~/.config/autostart/calendar-desk.desktop"
 dnf -y -q remove calendar-desk >/dev/null 2>&1; echo "remove exit $?"; echo "leftovers in system dirs:"; '"$leftovers"'; echo "user files left: $(ls ~tester/.config/calendar-desk ~tester/.config/autostart 2>&1 | tr "\n" " ")"'
[ "${ONLY:-}" = rpm ] || for img in ubuntu:24.04 ubuntu:22.04 debian:12; do echo "=== .deb on $img"; docker run --rm -v "$d:/pkg:ro" $img bash -c "$deb_test"; done
echo "=== .rpm on fedora:40"; docker run --rm -v "$d:/pkg:ro" fedora:40 bash -c "$rpm_test"
