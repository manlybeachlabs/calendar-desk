# Contributing to Calendar Desk

Thank you for helping. Issues and pull requests are welcome, and small ones are the best kind. By taking part you agree to follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## Your first contribution, in five steps

1. Pick something: a bug you hit, a line in the docs that confused you, or an idea from the [roadmap](docs/roadmap.md). For anything bigger than a small fix, open an issue first and say what you plan, so nobody builds the same thing twice.
2. Fork the repo and make a branch.
3. Build and run the checks below. They need no network and no Google account, and take a few minutes at most.
4. Make your change, with a test if it changes what the app shows (see "How to work on it").
5. Open a pull request. The template asks what changes for the user and what you tested.

Calendar Desk runs on macOS, Windows and Linux, from one repository: the Mac app is Swift (plain AppKit with one dependency, Sparkle, for updates), the Windows and Linux apps are C# on .NET 8 and share one core. [docs/repository.md](docs/repository.md) shows where everything lives and [docs/how-it-works.md](docs/how-it-works.md) says which file does what.

## Report a problem or suggest something

Use the [issue templates](https://github.com/manlybeachlabs/calendar-desk/issues/new/choose): one for a bug, one for an idea. Say which system (macOS, Windows or Linux, and its version) and which Calendar Desk version you use (Settings & More shows it). Never paste cookies, API keys or your private calendar address into an issue, a screenshot or a log. For a security problem, read [SECURITY.md](SECURITY.md) first.

## Build and test

Every test runs without network and without a Google account, on made-up meetings and a fixed clock. All three apps check the same expected results in `shared/tests` (see [docs/repository.md](docs/repository.md)).

### macOS (`apps/macos`)

You need macOS 13 or later and the Xcode command line tools (`xcode-select --install`). The one package dependency, Sparkle, is fetched by `swift build`. Building a release also builds firefoxpwa from source, which needs Rust's rustup (<https://rustup.rs>). `apps/macos/scripts/build-firefoxpwa.sh` does it with a pinned version, source checksum and Rust, and `FIREFOXPWA_DIR=<folder>` reuses a firefoxpwa you built before. A build without it is a developer build: it still offers the older Homebrew route in the welcome window.

```bash
cd apps/macos
swift build -c release     # build
Tests/run.sh               # golden-file tests; with node installed it also runs Tests/hook/hook.test.mjs
UPDATE=<name> Tests/run.sh # accept new output for one check; read the diff of shared/tests/expected before committing
scripts/build-release.sh   # universal Calendar Desk.app and dist/CalendarDesk-<version>.dmg
scripts/install.sh         # build and copy Calendar Desk.app into ~/Applications (no launch agent)
scripts/make-screenshots.sh   # the README pictures, from made-up meetings (needs the screen; see the top of the script)
```

### Windows (`apps/windows`) and the shared core (`core`)

You need Windows 10 or 11 (x64), the .NET 8 SDK and, for the installer, WiX 5 (`dotnet tool install --global wix --version 5.0.2`). Run the scripts from Git Bash.

```bash
dotnet test core/CalendarDesk.Core.Tests             # the shared core against the golden files
dotnet test apps/windows/CalendarDesk.Windows.Tests  # the Windows parts (date icon, tray, settings, live mode with made-up data)
apps/windows/installer/build.sh                      # apps/windows/artifacts/CalendarDesk-<version>-windows-x64.msi (per user, no admin)
```

`apps/windows/tests/` holds the checks with real clicks on a Windows PC (tray menu, Calendar window, install and uninstall).

### Linux (`apps/linux`)

You need the .NET 8 SDK, `clang` and `zlib1g-dev` (the app is one NativeAOT program), GTK 4.10+ and libadwaita 1.4+ (Ubuntu 24.04, Fedora 40), and docker or podman for the .rpm.

```bash
dotnet test core/CalendarDesk.Core.Tests     # the shared core against the golden files
dotnet test apps/linux/tests                 # the Linux parts (live JSON, tray mapping, setup, open at login)
apps/linux/packaging/build-deb.sh            # apps/linux/out/CalendarDesk-<version>-linux-x86_64.deb
apps/linux/packaging/build-rpm.sh            # the .rpm, built in a throw-away Fedora container
apps/linux/tools/test-packages.sh apps/linux/out   # install, run and remove both packages in clean containers
```

### The whole repository

```bash
scripts/check-repo.sh      # repo gate: links, utm tags, secrets, placeholders, shell syntax, marketing claims, pictures, Download links
```

Before you open a pull request, run the tests of the app you changed, the core tests if you changed `core/` or `shared/tests`, and `scripts/check-repo.sh`. CI runs the Mac tests and the repo gate.

Honest limits: the Google endpoint is unofficial, may conflict with Google's API terms and can change. Parsing, recurrence, menu text, link extraction and the reminder rules are covered by tests; the live Google calls and the windows are checked by hand.

## How to work on it

- Start with [docs/how-it-works.md](docs/how-it-works.md) (the data flow, and the command line modes for tests such as `--menu`, `--dump`, `--first-run-text` and `--setup-calendar-app`). Reminders and several accounts follow [docs/spec-reminders-accounts.md](docs/spec-reminders-accounts.md). Anything that opens a page or changes the menu list follows [docs/spec-calendar-browsing.md](docs/spec-calendar-browsing.md); add or update its case in [docs/test-cases-calendar-browsing.md](docs/test-cases-calendar-browsing.md). A change to the script inside the Calendar app (`DockIcon.swift`) needs a case in [docs/test-cases-calendar-window.md](docs/test-cases-calendar-window.md) and a check in `apps/macos/Tests/hook/hook.test.mjs`.
- The test hooks keep their original prefix (`NEXTCAL_*`); renaming them would only be churn.
- Tests run against `shared/tests/fixtures/sample.ics` with a fake clock (`NEXTCAL_NOW`) and a fixed time zone (`NEXTCAL_TZ`).
  Add a fixture event and a `check` line in `apps/macos/Tests/run.sh` for any parsing, menu or idle-icon change; when the change is in shared behaviour, make the C# core print the same (`core/CalendarDesk.Core.Tests`).
- Use scratch folders when you try the app: `NEXTCAL_HOME=/tmp/calendar-desk-test` keeps your own settings out of it, `NEXTCAL_ICS_FILES` gives it made-up accounts (see docs/how-it-works.md), and `NEXTCAL_OPEN_LOG=<file>` records the links the app would open instead of opening them.
- Never put real calendar data, cookies, API keys or private iCal addresses in fixtures, issues, screenshots or logs. Screenshots of the app must come from demo data.
- Keep the menu bar title short: a crowded menu bar hides long items (macOS puts them behind the « chevron).
- Links to Manly Beach Labs and X must go through `utmURL` in `apps/macos/Sources/CalendarDesk/Links+Brand.swift` (Mac) or `BrandLinks` in `core/` (Windows and Linux) and follow [docs/marketing.md](docs/marketing.md).
- Scripts are plain bash; `scripts/check-repo.sh` runs `bash -n` on every one.
- Test the welcome window without installing anything: `NEXTCAL_FAKE_DEPS=missing:brew,clt,firefoxpwa,runtime` (or `missing:runtime`, which is what a release build shows, or `ready`) fakes the requirements check, `NEXTCAL_FAKE_SESSION` fakes a sign-in, and `NEXTCAL_OPEN_LOG` records the install script instead of opening Terminal. Do not run the real install in tests.
- Keep live mode gentle: no shorter polling interval and no retries on HTTP 401, 403 or 429 (it pauses instead). It is unofficial, so every change to it is read with the [data flow in docs/how-it-works.md](docs/how-it-works.md) in mind. Keep the "Read this first" block of the README true.
- Keep the app free of analytics, tracking and background network calls other than the calendar requests and the daily update check (Sparkle's download of the feed, no profile). A change that adds any needs a clear discussion first.

## Writing docs

The docs use plain words and short sentences: say what the app does and what the reader does, and say the limits. They quote only what the app really shows: `scripts/doc-strings.sh` (part of `scripts/check-repo.sh`) checks every **bold** menu item and every quoted line against the app's strings. No numbers we have not measured, no user counts, and no claims from the "What NOT to claim" list in [docs/messaging.md](docs/messaging.md); the gate catches the common ones. Pictures in `docs/images/` are made with `apps/macos/scripts/make-screenshots.sh` from demo data.

## Pull requests

- Keep each one small and about one thing. Explain what changes for the user.
- Update the docs and the CHANGELOG when behaviour changes.
- Be honest about what you tested by hand. The live Google calls and the windows are not covered by the automatic tests.

## Releases

Maintainers: see [docs/releasing.md](docs/releasing.md).
