# Contributing to Calendar Desk

Thank you for helping. Issues and pull requests are welcome, and small ones are the best kind. By taking part you agree to follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## Your first contribution, in five steps

1. Pick something: a bug you hit, a line in the docs that confused you, or an idea from the [roadmap](docs/roadmap.md). For anything bigger than a small fix, open an issue first and say what you plan, so nobody builds the same thing twice.
2. Fork the repo and make a branch.
3. Build and run the checks below. They need no network and no Google account, and take a few minutes at most.
4. Make your change, with a test if it changes what the app shows (see "How to work on it").
5. Open a pull request. The template asks what changes for the user and what you tested.

Never used Swift? The code is plain AppKit with one dependency (Sparkle, for updates), and [docs/how-it-works.md](docs/how-it-works.md) says which file does what.

## Report a problem or suggest something

Use the [issue templates](https://github.com/manlybeachlabs/calendar-desk/issues/new/choose): one for a bug, one for an idea. Say which macOS version and which Calendar Desk version you use (Settings & More shows it). Never paste cookies, API keys or your private calendar address into an issue, a screenshot or a log. For a security problem, read [SECURITY.md](SECURITY.md) first.

## Build and test

You need macOS 13 or later and the Xcode command line tools (`xcode-select --install`). The one package dependency, Sparkle, is fetched by `swift build`. Building a release also builds firefoxpwa from source, which needs Rust's rustup (<https://rustup.rs>). `scripts/build-firefoxpwa.sh` does it with a pinned version, source checksum and Rust, and `FIREFOXPWA_DIR=<folder>` reuses a firefoxpwa you built before. A build without it is a developer build: it still offers the older Homebrew route in the welcome window.

```bash
swift build -c release     # build
Tests/run.sh               # golden-file tests (no network, no Google account); with node installed it also runs Tests/hook/hook.test.mjs
UPDATE=1 Tests/run.sh      # accept new output; read the diff of Tests/expected before committing
scripts/check-repo.sh      # repo gate: links, utm tags, secrets, placeholders, shell syntax, marketing claims, pictures, Download link
scripts/build-release.sh   # universal Calendar Desk.app and dist/CalendarDesk-<version>.dmg
scripts/install.sh         # build and copy Calendar Desk.app into ~/Applications (no launch agent)
scripts/make-screenshots.sh   # the README pictures, from made-up meetings (needs the screen; see the top of the script)
```

Run the first, second and fourth before you open a pull request. CI runs the same.

Honest limits: the Google endpoint is unofficial, may conflict with Google's API terms and can change. Parsing, recurrence, menu text, link extraction and the reminder rules are covered by tests; the live Google calls and the windows are checked by hand.

## How to work on it

- Start with [docs/how-it-works.md](docs/how-it-works.md) (the data flow, and the command line modes for tests such as `--menu`, `--dump`, `--first-run-text` and `--setup-calendar-app`). Reminders and several accounts follow [docs/spec-reminders-accounts.md](docs/spec-reminders-accounts.md). Anything that opens a page or changes the menu list follows [docs/spec-calendar-browsing.md](docs/spec-calendar-browsing.md); add or update its case in [docs/test-cases-calendar-browsing.md](docs/test-cases-calendar-browsing.md). A change to the script inside the Calendar app (`DockIcon.swift`) needs a case in [docs/test-cases-calendar-window.md](docs/test-cases-calendar-window.md) and a check in `Tests/hook/hook.test.mjs`.
- The test hooks keep their original prefix (`NEXTCAL_*`); renaming them would only be churn.
- Tests run against `Tests/fixtures/sample.ics` with a fake clock (`NEXTCAL_NOW`) and a fixed time zone (`NEXTCAL_TZ`).
  Add a fixture event and a `check` line in `Tests/run.sh` for any parsing, menu or idle-icon change.
- Use scratch folders when you try the app: `NEXTCAL_HOME=/tmp/calendar-desk-test` keeps your own settings out of it, `NEXTCAL_ICS_FILES` gives it made-up accounts (see docs/how-it-works.md), and `NEXTCAL_OPEN_LOG=<file>` records the links the app would open instead of opening them.
- Never put real calendar data, cookies, API keys or private iCal addresses in fixtures, issues, screenshots or logs. Screenshots of the app must come from demo data.
- Keep the menu bar title short: a crowded menu bar hides long items (macOS puts them behind the « chevron).
- Links to Manly Beach Labs and X must go through `utmURL` in `Sources/CalendarDesk/Links+Brand.swift` and follow [docs/marketing.md](docs/marketing.md).
- Scripts are plain bash; `bash -n scripts/*.sh` must pass.
- Test the welcome window without installing anything: `NEXTCAL_FAKE_DEPS=missing:brew,clt,firefoxpwa,runtime` (or `missing:runtime`, which is what a release build shows, or `ready`) fakes the requirements check, `NEXTCAL_FAKE_SESSION` fakes a sign-in, and `NEXTCAL_OPEN_LOG` records the install script instead of opening Terminal. Do not run the real install in tests.
- Keep live mode gentle: no shorter polling interval and no retries on HTTP 401, 403 or 429 (it pauses instead). It is unofficial, so every change to it is read with the [data flow in docs/how-it-works.md](docs/how-it-works.md) in mind. Keep the "Read this first" block of the README true.
- Keep the app free of analytics, tracking and background network calls other than the calendar requests and the daily update check (Sparkle's download of the feed, no profile). A change that adds any needs a clear discussion first.

## Writing docs

The docs use plain words and short sentences: say what the app does and what the reader does, and say the limits. They quote only what the app really shows: `scripts/doc-strings.sh` (part of `scripts/check-repo.sh`) checks every **bold** menu item and every quoted line against the app's strings. No numbers we have not measured, no user counts, and no claims from the "What NOT to claim" list in [docs/messaging.md](docs/messaging.md); the gate catches the common ones. Pictures in `docs/images/` are made with `scripts/make-screenshots.sh` from demo data.

## Pull requests

- Keep each one small and about one thing. Explain what changes for the user.
- Update the docs and the CHANGELOG when behaviour changes.
- Be honest about what you tested by hand. The live Google calls and the windows are not covered by `Tests/run.sh`.

## Releases

Maintainers: see [docs/releasing.md](docs/releasing.md).
