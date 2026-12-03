# The repository

One repository for Calendar Desk on macOS, Windows and Linux. Each app lives in its own folder; what they share sits beside them.

```
apps/
  macos/        the Mac app: a Swift package (Package.swift, Sources/CalendarDesk), its tests (Tests/run.sh, Tests/checks,
                Tests/hook), its scripts (scripts/build-release.sh, install.sh, build-firefoxpwa.sh, make-screenshots.sh …) and
                its icons and update key (assets/)
  windows/      the Windows app (WPF, .NET 8): CalendarDesk.Windows, its tests (CalendarDesk.Windows.Tests), a UI driver for the
                real-input checks (CalendarDesk.UiDriver), the per-user installer (installer/: WiX 5) and test scripts (tests/)
  linux/        the Linux app (GTK 4 and libadwaita through Gir.Core, .NET 8): src/, its tests (tests/), the desktop file and
                icons (data/), the .deb and .rpm packaging (packaging/) and test tools (tools/)
core/           the shared C# core of the Windows and Linux apps (CalendarDesk.Core) and its tests (CalendarDesk.Core.Tests):
                calendar reading, recurrence, Join rules, accounts, reminders, the menu model
shared/
  tests/        the test contract of all three apps: expected/ (the golden files: the text each check must print) and
                fixtures/ (made-up calendars and inputs). The Mac tests write and compare all of them; the C# tests reproduce
                the ones the core covers.
  brand/        the Calendar Desk artwork (logo and date icon, SVG and PNG, light and dark) the apps' icons come from
docs/           the pages for people who use the app (install guides per system, FAQ, privacy, troubleshooting) and for
                people who work on it (how it works, specs, test cases, releasing, this page); pictures in docs/images
scripts/        checks of the whole repository: check-repo.sh (the gate CI runs), check-download-link.sh, doc-strings.sh,
                apply-repo-settings.sh
VERSION         one version for all three apps (the release sets it)
CHANGELOG.md, README.md, LICENSE, CONTRIBUTING.md, SECURITY.md, CODE_OF_CONDUCT.md, THIRD-PARTY-NOTICES.md
```

## Rules of the layout

- **Each app builds from its own folder.** The Mac tests and scripts run in `apps/macos` (they `cd` there themselves), so
  `Sources/`, `scripts/` and `Tests/` inside them are the Mac's; repo-wide files are reached as `../../`.
- **One core, edited in one place.** `core/` is the only copy of the C# core. The Windows and Linux projects reference it
  (`../../../core/CalendarDesk.Core`); a change to it is tested on both systems.
- **One contract.** A behaviour that all apps share (what the menu says, which link becomes Join, when a reminder shows) is a
  golden file in `shared/tests/expected`. The Mac app is the reference: its run writes the file, the C# core must print the
  same text. `core/README.md` lists the goldens that are Mac-only.
- **One version.** `VERSION` and `CHANGELOG.md` are shared; each app's build reads `VERSION`.
- Release files are named `CalendarDesk-<version>.dmg`, `CalendarDesk-<version>-windows-x64.msi`,
  `CalendarDesk-<version>-linux-x86_64.deb` and `CalendarDesk-<version>-linux-x86_64.rpm`.

How to build and test each app: [CONTRIBUTING.md](../CONTRIBUTING.md#build-and-test).
