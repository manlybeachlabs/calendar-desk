# Calendar Desk for Linux: the files are staged by build-rpm.sh (a NativeAOT build), this spec only packs them.
%global debug_package %{nil}
%global __strip /bin/true
%global _build_id_links none
Name:           calendar-desk
Version:        @VERSION@
Release:        1
Summary:        Google Calendar as a desktop app, with your next meeting in the tray
License:        MIT
URL:            https://github.com/manlybeachlabs/calendar-desk
BuildArch:      x86_64
AutoReqProv:    no
Requires:       gtk4 >= 4.10
Requires:       libadwaita >= 1.4
Requires:       libicu
Requires:       sqlite-libs
Requires:       libX11
Requires:       hicolor-icon-theme
Requires:       util-linux
Requires:       glibc
Requires:       libstdc++
Requires:       libz.so.1()(64bit)
Requires:       openssl-libs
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
