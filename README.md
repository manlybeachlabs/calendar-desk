# NextCal: Google Calendar for Mac, with a menu bar for your next meeting

**NextCal turns Google Calendar into a proper Mac app and puts your next meeting in the menu bar.**
Join Google Meet or Zoom calls with one click, open the documents and links attached to an event
straight from the menu, and keep the Calendar window as its own app with tabs and a date icon.

There is **no Google Cloud project, no OAuth setup and no extra account**: NextCal reuses the Google
sign-in of the Calendar app window.

```
 ▸ Team standup · 10m                         ← menu bar: running meeting, minutes left
┌──────────────────────────────────────────────────────┐
│ Today · Tue 1 Dec                                     │
│ ▸ 10:15–10:30  Team standup               ( ▶ Join ) │  ← click the row: opens the event in the Calendar app
│ 14:00–15:00  Monthly all-hands                        │
│ 15:00–16:00  Planning review              ( ▶ Join ) │  ← click Join: the call opens in the Calendar app
│      📄 Agenda                                        │  ← documents and links of the event
│      ▦  Q1 numbers                                    │
│      🔗 Home screen designs                           │
│      +2 more                                          │
│ ───────────────────────────────────────────────────── │
│ Tomorrow · Wed 2 Dec                                  │
│ 10:00–11:00  Design review                ( ▶ Join ) │
│ ───────────────────────────────────────────────────── │
│ Join “Team standup”                              ⌘J   │
│ Open Google Calendar                             ⌘O   │
│ Refresh now                                      ⌘R   │
│ Updated 10:16 · Calendar app                          │
└──────────────────────────────────────────────────────┘
```

## What you get

| | |
|---|---|
| **Next meeting in the menu bar** | Title and countdown ("Planning review · 12m"), `▸` while a meeting runs, "No more meetings" when the day is done. |
| **Upcoming only** | Today and tomorrow. Finished meetings disappear. When nothing is left the menu says "No more meetings today". |
| **One click to the event** | Click a row and the Calendar app opens the week of that event with the event selected. |
| **Separate Join button** | Google Meet, Zoom, Microsoft Teams, Webex and Whereby links get their own button. The call opens inside the Calendar app, not in your default browser. `⌘J` joins the current or next meeting. |
| **Docs and links of each event** | Drive attachments (meeting notes, agendas) and links in the description appear under the event: Google Docs, Sheets, Slides, Figma, Notion, GitHub and any other link. Google pages open in the Calendar app, other sites in your browser. |
| **Calendar as a Mac app** | Its own window, Dock icon, tabs and Cmd-Tab entry, using a real Firefox engine so Google sign-in, passkeys and Meet work. |
| **Date icon** | The app icon shows today's weekday and day number, like Apple's Calendar. |
| **Private by design** | Everything runs on your Mac. No server, no analytics. See [Privacy](#privacy-and-security). |

## Install

Requirements: macOS 13 or later, the Xcode command line tools (`xcode-select --install`) and [Homebrew](https://brew.sh).

```bash
brew install firefoxpwa && firefoxpwa runtime install     # the engine of the Calendar app

git clone https://github.com/<your-account>/nextcal.git
cd nextcal
scripts/setup-calendar-app.sh      # creates the "Google Calendar" Mac app; sign in to Google in its window once
scripts/install.sh                 # builds NextCal.app into ~/Applications and starts it at login
scripts/date-icon.sh --install     # optional: icon follows today's date
```

Already have a Google Calendar web app made with Firefox PWA? Skip the first script: NextCal finds it
by its address (`calendar.google.com`).

Uninstall: `scripts/uninstall.sh` (add `--purge` to delete settings too).

## How it works

```
 Calendar app (Firefox PWA)          NextCal.app (menu bar, Swift)
 ┌────────────────────────┐         ┌───────────────────────────────────────────┐
 │ calendar.google.com    │ cookies │ reads the signed-in session of that app   │
 │ signed in with Google  ├────────▶│ asks Google's web endpoint for events     │
 └───────────▲────────────┘         │ builds title + menu, refreshes every 2 min│
             │ opens events, Meet,  └───────────────┬───────────────────────────┘
             │ Docs in a new tab                    │ fallback: secret iCal address
             └──────────────────────────────────────┘
```

1. `setup-calendar-app.sh` creates the Calendar app with its own Firefox profile, tabs on, and
   "open in a new tab" for pages sent from the menu bar.
2. NextCal reads a copy of that profile's cookie store and calls the same web endpoint that
   calendar.google.com calls itself, read-only, for the calendars you have switched on.
   Recurring events are expanded by Google.
3. If that fails (signed out, endpoint changed), NextCal can use your calendar's secret iCal address as a
   fallback: choose "Fallback: use ICS address from clipboard" in the menu.

More detail in [docs/how-it-works.md](docs/how-it-works.md).

## Privacy and security

- NextCal talks to Google only, from your Mac, with your own sign-in. There is no NextCal server.
- It reads the cookie store of the Calendar app's profile (a temporary copy, deleted right away). Cookies are never
  printed, logged or written anywhere else.
- It stores in `~/.config/nextcal/` (mode 700): the public web API key of calendar.google.com (`web-api-key.txt`),
  and, only if you use the fallback, your secret iCal address (`ics-url.txt`, mode 600).
- It requests read-only data: calendars, events, attachments, links.
- Do not paste cookies, API keys or secret iCal addresses into issues. Anyone with your secret iCal address can read your calendar;
  you can reset it in Google Calendar settings.
- The app is signed ad hoc on your own Mac. It is not notarized and is meant to be built from source.

## Limits you should know

- **It uses Google's web endpoint, not the official Calendar API.** That is what makes the setup free of Google Cloud,
  but Google can change it without notice. When that happens NextCal shows a warning and falls back to ICS (slower:
  Google updates iCal feeds with a delay of up to a few hours) until it is updated. Whether this fits Google's terms for
  your account is for you to judge; NextCal only reads your own calendar with your own session.
- Uses the first Google account of the Calendar app. Calendars you switched off in Google Calendar are not shown.
- Document titles come from attachments and link text; a bare Google Doc link shows as "Google Doc".
- Join links outside Meet/Zoom/Teams/Webex/Whereby are listed as normal links.
- macOS hides menu bar items that do not fit. If NextCal disappears behind the « chevron, close another menu bar item.
- Tests cover parsing, recurrence, the menu text and link extraction. The scripts and the live Google calls are checked by hand.

## FAQ

**Does it work with Google Workspace accounts?** It works with the account you sign in with; workspace policies that block sign-in in Firefox would block it too.

**Why Firefox PWA and not Chrome?** Google sign-in works in a real browser engine, and
[Firefox PWA](https://pwasforfirefox.filips.si/) gives each web app its own window, tabs and profile.

**Can I change the weekday colour of the icon?** `ACCENT=ff3b30 scripts/date-icon.sh` (Apple red).

**Can I open documents in my default browser instead?** Change `openLinkURL` in `Sources/NextCal/CalendarApp.swift`.

**Is there an alternative?** For a menu bar only, there are other tools such as MeetingBar. NextCal's focus is the
whole loop: the Calendar as a Mac app, the next meeting, the Join button and the event's documents, with a sign-in you already have.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Run `Tests/run.sh` before sending a change.

## License

[MIT](LICENSE) © Hong Bin

NextCal is an independent project. It is not affiliated with, endorsed by or sponsored by Google LLC.
Google Calendar, Google Meet, Google Docs and Google Drive are trademarks of Google LLC.

<!-- GitHub topics to set: google-calendar, menu-bar, menubar, macos, swift, google-meet, zoom, calendar,
     meeting, productivity, firefox-pwa, next-meeting, desktop-app -->
