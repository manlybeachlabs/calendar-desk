# Contributing to Calendar Desk

Thank you for helping. Issues and pull requests are welcome. By taking part you agree to follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## Report a problem or suggest something

Use the issue templates. Say which macOS version and which Calendar Desk version you use (Settings & About shows it). Never paste cookies, API keys or your private calendar address into an issue, a screenshot or a log. For a security problem, read [SECURITY.md](SECURITY.md) first.

## Build and test

You need macOS 13 or later and the Xcode command line tools (`xcode-select --install`). There are no other dependencies.

```bash
swift build -c release     # build
Tests/run.sh               # golden-file tests (no network, no Google account); with node installed it also runs Tests/hook/hook.test.mjs
UPDATE=1 Tests/run.sh      # accept new output; read the diff of Tests/expected before committing
scripts/check-repo.sh      # repo gate: links, utm tags, secrets, placeholders, shell syntax
```

Run all three before you open a pull request. CI runs the same.

## How to work on it

- Start with [docs/how-it-works.md](docs/how-it-works.md). Anything that opens a page or changes the menu list follows [docs/spec-calendar-browsing.md](docs/spec-calendar-browsing.md); add or update its case in [docs/test-cases-calendar-browsing.md](docs/test-cases-calendar-browsing.md). A change to the script inside the Calendar app (`DockIcon.swift`) needs a case in [docs/test-cases-calendar-window.md](docs/test-cases-calendar-window.md) and a check in `Tests/hook/hook.test.mjs`.
- The test hooks keep their original prefix (`NEXTCAL_*`); renaming them would only be churn.
- Tests run against `Tests/fixtures/sample.ics` with a fake clock (`NEXTCAL_NOW`) and a fixed time zone (`NEXTCAL_TZ`).
  Add a fixture event and a `check` line in `Tests/run.sh` for any parsing, menu or idle-icon change.
- Use scratch folders when you try the app: `NEXTCAL_HOME=/tmp/manly-calendar-test` keeps your own settings out of it, and `NEXTCAL_OPEN_LOG=<file>` records the links the app would open instead of opening them.
- Never put real calendar data, cookies, API keys or private iCal addresses in fixtures, issues, screenshots or logs. Screenshots of the app must come from demo data.
- Keep the menu bar title short: a crowded menu bar hides long items (macOS puts them behind the « chevron).
- Links to Manly Beach Labs and X must go through `utmURL` in `Sources/CalendarDesk/Links+Brand.swift` and follow [docs/marketing.md](docs/marketing.md).
- Scripts are plain bash; `bash -n scripts/*.sh` must pass.
- Test the welcome window without installing anything: `NEXTCAL_FAKE_DEPS=missing:brew,clt,firefoxpwa,runtime` (or `ready`) fakes the requirements check, `NEXTCAL_FAKE_SESSION` fakes a sign-in, and `NEXTCAL_OPEN_LOG` records the install script instead of opening Terminal. Do not run the real install in tests.
- Keep live mode gentle: no shorter polling interval and no retries on HTTP 401, 403 or 429 (it pauses instead). It is unofficial, so every change to it is read with the [data flow in docs/how-it-works.md](docs/how-it-works.md) in mind. Keep the "Read this first" block of the README true.
- Keep the app free of analytics, tracking and background network calls other than the calendar requests. A change that adds any needs a clear discussion first.

## Pull requests

- Keep each one small and about one thing. Explain what changes for the user.
- Update the docs and the CHANGELOG when behaviour changes.
- Be honest about what you tested by hand. The live Google calls and the windows are not covered by `Tests/run.sh`.

## Releases

Maintainers: see [docs/releasing.md](docs/releasing.md).
