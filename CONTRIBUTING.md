# Contributing

Issues and pull requests are welcome.

```bash
swift build -c release     # build
Tests/run.sh               # golden-file tests (no network, no Google account)
UPDATE=1 Tests/run.sh      # accept new output; read the diff of Tests/expected before committing
```

- Tests run against `Tests/fixtures/sample.ics` with a fake clock (`NEXTCAL_NOW`) and a fixed time zone (`NEXTCAL_TZ`).
  Add a fixture event and a `check` line in `Tests/run.sh` for any parsing or menu change.
- Never put real calendar data, cookies, API keys or secret iCal addresses in fixtures, issues or logs.
- Keep the menu bar title short: a crowded menu bar hides long items (macOS puts them behind the « chevron).
- Scripts are plain bash; run `bash -n scripts/*.sh` before sending a change.
