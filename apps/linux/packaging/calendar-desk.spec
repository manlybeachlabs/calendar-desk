# Calendar Desk for Linux (x86_64 and aarch64; Fedora and openSUSE; the CPU comes from rpmbuild --target): the files are staged by build-rpm.sh (a NativeAOT build), this spec only packs them.
%global debug_package %{nil}
%global __strip /bin/true
%global _build_id_links none
Name:           calendar-desk
Version:        @VERSION@
Release:        1
Summary:        Google Calendar as a desktop app, with your next meeting in the tray
License:        MIT
URL:            https://github.com/manlybeachlabs/calendar-desk
AutoReqProv:    no
# Library names (sonames) rather than package names: Fedora and openSUSE call the packages differently (gtk4 / libgtk-4-1,
# sqlite-libs / libsqlite3-0, openssl-libs / libopenssl3) but both provide these. ICU: Fedora's libicu, openSUSE's icu (which pulls
# its current libicuNN). The aarch64 libraries provide the same names with (64bit).
Requires:       libgtk-4.so.1()(64bit)
Requires:       libadwaita-1.so.0()(64bit)
Requires:       (libicu or icu)
Requires:       libsqlite3.so.0()(64bit)
Requires:       libX11.so.6()(64bit)
Requires:       libz.so.1()(64bit)
Requires:       libssl.so.3()(64bit)
Requires:       libstdc++.so.6()(64bit)
Requires:       hicolor-icon-theme
Requires:       util-linux
Recommends:     gnome-shell-extension-appindicator
Suggests:       firefoxpwa

%description
Calendar Desk shows today and tomorrow in a tray menu, with Join for every call
service, and reminds you before a meeting: a notice, a tray signal and a full
screen card. The calendar window runs in its own Firefox engine (Firefox PWA).
On GNOME the tray needs the AppIndicator extension.

%install
mkdir -p %{buildroot}
cp -a @STAGE@/. %{buildroot}/

%files
%{_bindir}/calendar-desk
%{_datadir}/applications/com.manlybeachlabs.CalendarDesk.desktop
%{_datadir}/icons/hicolor/*/apps/calendar-desk*.svg
%dir %{_datadir}/doc/calendar-desk
%{_datadir}/doc/calendar-desk/copyright
%dir %{_prefix}/lib/calendar-desk
%{_prefix}/lib/calendar-desk/uninstall-user-data

%post
command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -q -t -f %{_datadir}/icons/hicolor || :
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database -q %{_datadir}/applications || :

%preun
# a real removal (not an upgrade): stop the running copy and take away what it keeps for each person; Firefox PWA and its engine stay
if [ "$1" = 0 ]; then
  pkill -x calendar-desk >/dev/null 2>&1 || :
  for h in /home/*; do
    [ -d "$h" ] || continue
    u=$(stat -c %U "$h" 2>/dev/null) || continue
    [ "$u" != root ] || continue
    runuser -u "$u" -- env -i HOME="$h" PATH=/usr/bin:/bin /usr/bin/calendar-desk --uninstall-user-data >/dev/null 2>&1 || :
  done
fi
exit 0

%postun
if [ "$1" = 0 ]; then
  command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -q -t -f %{_datadir}/icons/hicolor || :
  command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database -q %{_datadir}/applications || :
fi
exit 0
