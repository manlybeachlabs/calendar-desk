# How NextCal works

## Pieces

| Piece | What it is | Where |
|---|---|---|
| Calendar app | calendar.google.com as a Mac app, made with [Firefox PWA](https://pwasforfirefox.filips.si/) | `scripts/setup-calendar-app.sh` |
| Menu bar app | Swift, AppKit, no dependencies | `Sources/NextCal/` |
| Date icon | a script that renders the weekday and day number and writes the app icon | `scripts/date-icon.sh` |

## Source files

| File | Role |
|---|---|
| `main.swift` | command line modes (`--dump`, `--menu`, `--open-calendar`) and app start |
| `MenuBar.swift` | status item, title text, menu building |
| `RowViews.swift` | event row with its separate Join button (custom menu views) |
| `GoogleSession.swift` | reads the Calendar app's session, finds the web client key, calls the endpoint |
| `CalendarApp.swift` | opens pages in the Calendar app: focus the window, new tab, restart when it has no window |
| `Links.swift` | documents and links of an event |
| `ICS.swift`, `Recurrence.swift`, `EventBuilding.swift` | iCal fallback: parsing, repeat rules, event building |
| `Providers.swift`, `Loading.swift` | sources in priority order, the first that works wins |
| `Model.swift` | event model and the clock (`NEXTCAL_NOW` for tests) |

## Data flow

1. `Loading.swift` asks the sources in order: the Calendar app session first, the ICS address second. The first
   that succeeds wins. They are not merged: a stale ICS feed would bring back events that were deleted in Google.
2. The session source finds the Calendar app in firefoxpwa's `config.json` (the site whose address contains
   `calendar.google.com`), copies its `cookies.sqlite` to a temporary folder, reads the `google.com` cookies and builds the
   request headers the web client uses. The web client key is found in the calendar page and cached.
3. Events of the calendars you switched on are fetched for today and the next two days, with repeats expanded by Google.
   Events you declined and working-location entries are dropped.
4. `Links.swift` collects attachments and links from the description and location. Call links and calendar pages are
   excluded because they have their own buttons; `google.com/url?q=` redirects are unwrapped.
5. `MenuBar.swift` filters to upcoming events, builds the title and the menu, and refreshes every 2 minutes (the title every 20 seconds).

## Opening things in the Calendar app

`openInCalendarApp(url)` in `CalendarApp.swift`:

- no URL: if the app's window exists it is brought to the front, otherwise the app is started.
- URL: `firefoxpwa site launch --direct-launch <id> --url <url>` hands it to the running instance. The profile setting
  `firefoxpwa.launchType = 1` makes that a new tab of the existing window.
- the process can be alive without a window (all windows closed); firefoxpwa cannot open one again, so the process is restarted.

Event links use `calendar.google.com/calendar/u/0/r/week/<year>/<month>/<day>?eid=<event id>`, which shows that week with the event selected.

## Things learned the hard way

- The shared "Default" profile of firefoxpwa is not initialised: the app fails with "Profile Missing". The setup script makes a profile of its own.
- calendar.google.com has no web app manifest, so firefoxpwa cannot install it from the page; the setup script supplies one as a `data:` URL.
- Reading cookies with the right host rules matters: mixing cookies of different hosts makes Google redirect to the sign-in page.
- The web endpoint rejects requests whose `Origin` header does not match; the working combination is `Origin: https://clients6.google.com` with `X-Origin: https://calendar.google.com`.
- macOS hides status items that do not fit in the menu bar, so the title is kept short.

## Tests

`Tests/run.sh` runs `--dump` and `--menu` against `Tests/fixtures/sample.ics` with a fake clock and time zone and compares
the output with `Tests/expected/`. The fixture covers repeat rules (weekly, monthly "first Tuesday", count), a moved occurrence,
an excluded date, UTC and zoned times, all-day events, cancelled events, and links in plain text, HTML, attachments and redirects.
