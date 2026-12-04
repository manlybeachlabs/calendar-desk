#!/bin/bash
# Install tests of the x86_64 packages, each in a clean throw-away container of the distribution it is for:
#   .deb     Ubuntu 24.04, Debian 13, Linux Mint 22
#   .rpm     Fedora 41, Fedora 42, openSUSE Tumbleweed
#   .tar.gz  Arch Linux (the "other distributions" file), installed for a normal user with install.sh, removed with uninstall.sh
# Each: install (the package manager pulls the dependencies; recommended packages left out: a desktop is not needed to test), `calendar-desk --version` says the version, the headless self-check
# (`calendar-desk --date-icon-svg <date>` draws the date icon with the core, no display needed), no library missing (ldd), then remove
# and look for leftovers (system folders, and a test person's settings and open-at-login entry, which the removal takes away).
# usage: apps/linux/tools/test-distros.sh <dir with CalendarDesk-<v>-linux-x86_64.{deb,rpm,tar.gz}> [results file]
#   ONLY="deb rpm tar"   a subset;   DOCKER   docker (default) or podman
# One line per test in the results file: RESULT <file> <distro> pass|fail <notes>. Images this run pulled are removed at the end
# (images that were on this computer before stay); containers run with --rm. Nothing is installed on this computer.
set -u
d=$(cd "${1:?directory with the packages}" && pwd); results=${2:-/dev/stdout}; docker=${DOCKER:-docker}; only=${ONLY:-deb rpm tar}
[ "$(uname -m)" = x86_64 ] || { echo "install tests run on an x86_64 computer (the aarch64 files are checked by package-arch.sh)" >&2; exit 2; }
deb=$(ls "$d"/CalendarDesk-*-linux-x86_64.deb 2>/dev/null | head -1); rpm=$(ls "$d"/CalendarDesk-*-linux-x86_64.rpm 2>/dev/null | head -1)
tgz=$(ls "$d"/CalendarDesk-*-linux-x86_64.tar.gz 2>/dev/null | head -1)
version=$(basename "${deb:-${rpm:-$tgz}}" | sed -E 's/^CalendarDesk-([0-9.]+)-linux-.*$/\1/')
before=$("$docker" images -q --no-trunc | sort -u)
cleanup() {
  local now id; now=$("$docker" images -q --no-trunc | sort -u)
  for id in $(comm -13 <(echo "$before") <(echo "$now")); do "$docker" rmi -f "$id" >/dev/null 2>&1 || true; done
}
trap cleanup EXIT

# the checks inside the container, after the install; prints "CHECK ok" or "CHECK fail <why>" lines
checks='v=$(calendar-desk --version 2>&1); echo "version: $v"; case "$v" in *"'"$version"'"*) echo "CHECK ok version";; *) echo "CHECK fail version: $v";; esac
 svg=$(calendar-desk --date-icon-svg 2026-12-04 2>&1 | head -c 200); case "$svg" in "<svg"*) echo "CHECK ok self-check";; *) echo "CHECK fail self-check: $svg";; esac
 m=$(ldd "$(command -v calendar-desk)" | grep -c "not found"); [ "$m" = 0 ] && echo "CHECK ok libraries" || echo "CHECK fail $m libraries missing"
 useradd -m tester 2>/dev/null; TH=$(getent passwd tester | cut -d: -f6); runuser -u tester -- env HOME=$TH sh -c "mkdir -p ~/.config/calendar-desk ~/.config/autostart; echo {} > ~/.config/calendar-desk/settings.json; echo x > ~/.config/autostart/calendar-desk.desktop"'
leftovers='l=$(find /usr /etc /opt /var/lib -iname "*calendar-desk*" -o -iname "*com.manlybeachlabs.CalendarDesk*" 2>/dev/null | grep -v "^/var/lib/\(apt\|dpkg\|dnf\|rpm\|zypp\|pacman\)" | head -3)
 [ -z "$l" ] && echo "CHECK ok removed" || echo "CHECK fail left: $l"
 u=$(ls $TH/.config/calendar-desk $TH/.config/autostart/calendar-desk.desktop 2>/dev/null); [ -z "$u" ] && echo "CHECK ok user files removed" || echo "CHECK fail user files left: $u"'
deb_test='export DEBIAN_FRONTEND=noninteractive; apt-get update -qq >/dev/null 2>&1; apt-get install -y -qq --no-install-recommends /pkg/'"$(basename "${deb:-x}")"' >/tmp/i.log 2>&1 && echo "CHECK ok install" || { echo "CHECK fail install: $(grep -iE "depends|unmet|E:" /tmp/i.log | head -3 | tr "\n" " ")"; exit 0; }
 '"$checks"'
 apt-get remove -y -qq calendar-desk >/dev/null 2>&1 && echo "CHECK ok remove command" || echo "CHECK fail remove command"
 '"$leftovers"
rpm_fedora='dnf -y -q --setopt=install_weak_deps=False install /pkg/'"$(basename "${rpm:-x}")"' >/tmp/i.log 2>&1 && echo "CHECK ok install" || { echo "CHECK fail install: $(tail -3 /tmp/i.log | tr "\n" " ")"; exit 0; }
 '"$checks"'
 dnf -y -q remove calendar-desk >/dev/null 2>&1 && echo "CHECK ok remove command" || echo "CHECK fail remove command"
 '"$leftovers"
rpm_suse='zypper -n -q --no-gpg-checks install --no-recommends --allow-unsigned-rpm /pkg/'"$(basename "${rpm:-x}")"' >/tmp/i.log 2>&1 && echo "CHECK ok install" || { echo "CHECK fail install: $(tail -3 /tmp/i.log | tr "\n" " ")"; exit 0; }
 zypper -n -q install util-linux procps findutils >/dev/null 2>&1
 '"$checks"'
 zypper -n -q remove calendar-desk >/dev/null 2>&1 && echo "CHECK ok remove command" || echo "CHECK fail remove command"
 '"$leftovers"
tar_arch='pacman -Sy --noconfirm --needed gtk4 libadwaita icu sqlite libx11 hicolor-icon-theme >/tmp/d.log 2>&1 || { echo "CHECK fail dependencies: $(tail -2 /tmp/d.log)"; exit 0; }
 useradd -m tester; TH=$(getent passwd tester | cut -d: -f6); mkdir -p /tmp/u && tar -xzf /pkg/'"$(basename "${tgz:-x}")"' -C /tmp/u && chown -R tester /tmp/u
 runuser -u tester -- env HOME=$TH sh -c "cd /tmp/u/calendar-desk-*/ && ./install.sh" >/tmp/i.log 2>&1 && echo "CHECK ok install" || { echo "CHECK fail install: $(tail -3 /tmp/i.log)"; exit 0; }
 export PATH=$TH/.local/bin:$PATH
 runuser -u tester -- env HOME=$TH sh -c "mkdir -p ~/.config/calendar-desk ~/.config/autostart; echo {} > ~/.config/calendar-desk/settings.json; echo x > ~/.config/autostart/calendar-desk.desktop"
 v=$(runuser -u tester -- $TH/.local/bin/calendar-desk --version 2>&1); echo "version: $v"; case "$v" in *"'"$version"'"*) echo "CHECK ok version";; *) echo "CHECK fail version: $v";; esac
 svg=$(runuser -u tester -- $TH/.local/bin/calendar-desk --date-icon-svg 2026-12-04 2>&1 | head -c 200); case "$svg" in "<svg"*) echo "CHECK ok self-check";; *) echo "CHECK fail self-check: $svg";; esac
 grep -q "^Exec=$TH/.local/bin/calendar-desk" $TH/.local/share/applications/com.manlybeachlabs.CalendarDesk.desktop && echo "CHECK ok menu entry" || echo "CHECK fail menu entry"
 runuser -u tester -- env HOME=$TH $TH/.local/lib/calendar-desk/uninstall.sh >/dev/null 2>&1 && echo "CHECK ok remove command" || echo "CHECK fail remove command"
 l=$(find $TH/.local -iname "*calendar-desk*" -o -iname "*com.manlybeachlabs*" 2>/dev/null | head -3); [ -z "$l" ] && echo "CHECK ok removed" || echo "CHECK fail left: $l"
 u=$(ls $TH/.config/calendar-desk $TH/.config/autostart/calendar-desk.desktop 2>/dev/null); [ -z "$u" ] && echo "CHECK ok user files removed" || echo "CHECK fail user files left: $u"'

run() {   # run <file> <label> <image> <script>
  local file=$1 label=$2 image=$3 script=$4 out fails
  [ -n "$file" ] || { echo "RESULT - $label fail no package file" >> "$results"; return; }
  echo "=== $(basename "$file") on $label ($image)" >&2
  out=$("$docker" run --rm --platform linux/amd64 -v "$d:/pkg:ro" "$image" bash -c "$script" 2>&1)
  echo "$out" | sed 's/^/    /' >&2
  fails=$(echo "$out" | grep "^CHECK fail" | sed 's/^CHECK fail //' | tr '\n' ';')
  if [ -z "$fails" ] && echo "$out" | grep -q "^CHECK ok removed"; then
    echo "RESULT $(basename "$file") $label pass $(echo "$out" | grep -c '^CHECK ok') checks: install, --version $version, self-check, libraries, remove, no leftovers" >> "$results"
  else echo "RESULT $(basename "$file") $label fail ${fails:-incomplete run}" >> "$results"; fi
}
case " $only " in *" deb "*)
  run "$deb" ubuntu-24.04 ubuntu:24.04 "$deb_test"
  run "$deb" debian-13 debian:13 "$deb_test"
  run "$deb" linux-mint-22 linuxmintd/mint22-amd64 "$deb_test" ;; esac
case " $only " in *" rpm "*)
  run "$rpm" fedora-41 fedora:41 "$rpm_fedora"
  run "$rpm" fedora-42 fedora:42 "$rpm_fedora"
  run "$rpm" opensuse-tumbleweed opensuse/tumbleweed "$rpm_suse" ;; esac
case " $only " in *" tar "*)
  run "$tgz" arch-linux archlinux:latest "$tar_arch" ;; esac
exit 0
