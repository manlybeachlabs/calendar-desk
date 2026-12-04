#!/bin/bash
# Checks a Calendar Desk .msi for the build process (Git Bash on Windows). Prints key=value lines; the last one is result=pass|fail.
#   apps/windows/tests/package-check.sh <msi> <x64|arm64> <publish folder of that build> [--install]
# Always: the package's platform (x64;… or Arm64;…), its version, and the PE machine type of CalendarDesk.exe in the publish folder the
# package was made from. --install (only on a computer of the same CPU): a per-user silent install, the installed program's machine type
# and version, the Apps list entry, the app's headless menu (--menu) in a throw-away settings folder (like the beta tests: nothing of
# this computer's own setup is read or written), a start in the tray for 8 seconds, then uninstall and a look for leftovers.
# It refuses to install when Calendar Desk is installed already or has settings on this computer (someone's real copy).
set -u; export MSYS_NO_PATHCONV=1
MSI=$1; WANT=$2; PUB=$3; INSTALL=${4:-}
here=$(cd "$(dirname "$0")" && pwd -W)
fails=0; kv() { echo "$1=$2"; }; fail() { echo "problem=$*"; fails=$((fails+1)); }
info() { powershell -NoProfile -ExecutionPolicy Bypass -File "$here/package-info.ps1" "$@" | tr -d '\r'; }
VERSION=$(basename "$MSI" | sed -E 's/^CalendarDesk-([0-9.]+)-windows-.*$/\1/')
case "$WANT" in x64) TPL=x64; MACH=x64 ;; arm64) TPL=Arm64; MACH=arm64 ;; *) echo "arch is x64 or arm64" >&2; exit 2 ;; esac
I=$(info -Msi "$(cygpath -w "$MSI")" -Exe "$(cygpath -w "$PUB/CalendarDesk.exe")"); echo "$I"
grep -q "^msi_template=$TPL;" <<<"$I" || fail "the package's platform is not $TPL"
grep -q "^msi_version=$VERSION" <<<"$I" || fail "the package's version is not $VERSION"
grep -q "^exe_machine=$MACH " <<<"$I" || fail "CalendarDesk.exe is not a $MACH program"
if [ "$INSTALL" = --install ]; then
  APPDIR="$LOCALAPPDATA/Programs/Calendar Desk"; T=$(mktemp -d); TW=$(cygpath -w "$T")
  if [ -d "$APPDIR" ] || [ -d "$APPDATA/CalendarDesk" ]; then fail "Calendar Desk is installed or set up on this computer already: not touched"; kv result fail; exit 1; fi
  sm() { ls "$APPDATA/Microsoft/Windows/Start Menu/Programs" | grep -ci 'Calendar Desk'; }; sm_before=$(sm)
  ffpwa_before=$([ -d "$LOCALAPPDATA/Programs/FirefoxPWA" ] && echo present || echo absent)
  msiexec /i "$(cygpath -w "$MSI")" /qn /norestart LAUNCH_AFTER_INSTALL=0; rc=$?; kv install_exit $rc; [ $rc = 0 ] || fail "msiexec /i exit $rc"
  I2=$(info -Exe "$(cygpath -w "$APPDIR/CalendarDesk.exe")"); echo "$I2" | sed 's/^/installed_/'
  grep -q "^exe_machine=$MACH " <<<"$I2" || fail "the installed program is not a $MACH program"
  grep -q "^exe_version=$VERSION" <<<"$I2" || fail "the installed program is not version $VERSION"
  dv=$(info -Installed | sed -n 's/^installed=//p')
  kv apps_list_version "${dv:-none}"; [ "${dv:-}" = "$VERSION" ] || fail "Windows Installer does not list Calendar Desk $VERSION for this user"
  kv start_menu_entry "$(ls "$APPDATA/Microsoft/Windows/Start Menu/Programs/Calendar Desk" 2>/dev/null | grep -c 'Calendar Desk.lnk')"
  # the app itself, isolated: its own settings and Calendar window folders in the throw-away folder, no open-at-login entry
  export NEXTCAL_HOME="$TW\\settings" NEXTCAL_PWA_DIR="$TW\\pwa" FFPWA_USERDATA="$TW\\pwa" NEXTCAL_NO_LOGIN_ITEM=1
  menu=$("$APPDIR/CalendarDesk.exe" --menu 2>&1 | tr -d '\r'); rc=$?
  kv menu_exit $rc; kv menu_lines "$(grep -c . <<<"$menu")"; echo "$menu" | head -6 | sed 's/^/menu: /'
  [ $rc = 0 ] && [ "$(grep -c . <<<"$menu")" -ge 2 ] || fail "the headless menu (--menu) did not come"
  ( "$APPDIR/CalendarDesk.exe" --tray-only --allow-second >/dev/null 2>&1 & ); sleep 8
  running=$(tasklist /FI 'IMAGENAME eq CalendarDesk.exe' /NH | grep -c CalendarDesk.exe); kv running_after_8s "$running"
  [ "$running" -ge 1 ] || fail "the app did not keep running in the tray"
  taskkill /IM CalendarDesk.exe /F >/dev/null 2>&1; sleep 2
  unset NEXTCAL_HOME NEXTCAL_PWA_DIR FFPWA_USERDATA NEXTCAL_NO_LOGIN_ITEM
  msiexec /x "$(cygpath -w "$MSI")" /qn /norestart; rc=$?; kv uninstall_exit $rc; [ $rc = 0 ] || fail "msiexec /x exit $rc"
  sleep 5
  kv app_folder_after "$([ -d "$APPDIR" ] && echo LEFT || echo gone)"; [ ! -d "$APPDIR" ] || fail "the app folder is left"
  kv start_menu_entries "$sm_before before, $(sm) after"; [ "$(sm)" -le "$sm_before" ] || fail "a Start menu entry is left"
  dv=$(info -Installed | sed -n 's/^installed=//p'); kv installed_after "${dv:-none}"; [ "${dv:-none}" = none ] || fail "Windows Installer still lists Calendar Desk"
  reg query 'HKCU\Software\Manly Beach Labs' >/dev/null 2>&1 && fail "the registry key is left"
  kv run_entry_after "$(reg query 'HKCU\Software\Microsoft\Windows\CurrentVersion\Run' 2>/dev/null | grep -c CalendarDesk)"
  kv firefoxpwa_program "$ffpwa_before -> $([ -d "$LOCALAPPDATA/Programs/FirefoxPWA" ] && echo present || echo absent)"
  [ "$ffpwa_before" = absent ] || [ -d "$LOCALAPPDATA/Programs/FirefoxPWA" ] || fail "Firefox PWA of this computer was removed"
  rm -rf "$T"; kv test_level install
else
  kv test_level "arch"
fi
[ $fails = 0 ] && kv result pass || { kv result fail; exit 1; }
