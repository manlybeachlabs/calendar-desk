# Calendar Desk for Linux (first native version, branch `linux`)

C# on .NET 8, GTK 4 and libadwaita through [Gir.Core](https://gircore.github.io/). No Python, no Rust in the app. The core (Join rules, ICS and
recurrence, reminder planner, accounts, menu model) is the shared `core/CalendarDesk.Core` of this repository, used read-only;
its 73 tests reproduce the `shared/tests/expected/*` goldens that the Mac app writes.

| Part | How |
| --- | --- |
| Tray | StatusNotifierItem + DBusMenu written on `Tmds.DBus.Protocol` (`src/Tray/Sni.cs`). GNOME shows it with the AppIndicator extension (Ubuntu enables it by default); KDE, XFCE and others natively. The tray registers after the first read: an item that registers while still loading leaves the GNOME extension without a menu. The text beside the icon (Ayatana label) is off by default (it stopped the click in the GNOME 46 extension); the text is the tooltip. |
| Calendar window | `firefoxpwa` (official .deb from its GitHub release) with Mozilla's Firefox as its runtime (`firefoxpwa runtime install`, not the snap). The Calendar app is `calendar.google.com` with its own profile, tab bar on, Calendar Desk's icon (`src/CalendarApp`). Meet opens in that window, Zoom and Teams in the default browser (the core's routing rule). |
| Live mode | Reads the Google sign-in from the firefoxpwa profile's cookies (`src/Core/LiveProvider.cs`, a port of the Mac `GoogleSession.swift`). Needs the owner's sign-in; parsing is tested with made-up JSON. |
| Reminders | The core's planner decides; `src/Reminders/ReminderUi.cs` shows. GNOME on Wayland cannot place app windows: a desktop notification (Join, Dismiss). X11 and KDE/wlroots (libgtk4-layer-shell): a small window at the top right. Full screen: one window per monitor. Tray signal at minute 1 (amber dot) and 0 (red dot) until clicked. |
| Settings, Welcome | libadwaita preferences window; Welcome checks and installs firefoxpwa and Firefox, then Sign In to Google. |
| Single instance, open at login | `Adw.Application` single instance; a second start hands over. `~/.config/autostart/calendar-desk.desktop`. |
| Package | `packaging/build-deb.sh`, `build-rpm.sh` and `build-tarball.sh` build `CalendarDesk-<version>-linux-<x86_64|aarch64>.{deb,rpm,tar.gz}` (NativeAOT binary, 12 MB; `ARCH=aarch64` cross-builds for ARM on an x86_64 computer, see `packaging/common.sh`). `tools/test-distros.sh` installs the x86_64 files in containers of each distribution; `tools/package-arch.sh` checks a file's CPU. `calendar-desk --uninstall-user-data` removes settings, the autostart entry and the Calendar window site; `apt remove --purge` removes the rest. |

## Build and test

```sh
dotnet test core/CalendarDesk.Core.Tests                   # the shared core: the goldens in shared/tests
dotnet test apps/linux/tests                               # Linux parts: live JSON, tray mapping, setup, autostart
apps/linux/packaging/build-deb.sh                          # needs clang and zlib1g-dev for NativeAOT
```

Fake calendars for every run: `eval "$(apps/linux/tools/fake-ics.sh /tmp/fake-cal 4)"` sets `NEXTCAL_ICS_FILES` (two accounts, Meet, Zoom,
Teams, documents) around "now". `tools/testdesk/` is an isolated headless GNOME session with real clicks and screenshots (see its README).
`tools/evidence.sh dark|light` runs one timeline and takes the pictures.

## Needs

`libgtk-4-1`, `libadwaita-1-0`, `libicu` (the core needs ICU cultures), `libsqlite3-0`, `libx11-6`. Runtime tools are installed by the Welcome window.
