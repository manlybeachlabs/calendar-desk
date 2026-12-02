<p align="center">
  <img src="assets/AppIcon.svg" width="88" height="88" alt="The Calendar Desk icon: a purple calendar with a lightning mark">
</p>

<div align="center">

# Calendar Desk

## Google Calendar on your desk.

A free Mac app for people whose day is Google Calendar meetings: your next meeting in the menu bar with a one-click Join, and Google Calendar in its own Mac window, with today's date on its Dock icon.

</div>

<p align="center">
  <a href="https://github.com/manlybeachlabs/calendar-desk/releases"><img src="https://img.shields.io/badge/Download_for_Mac-free-6450D5?style=for-the-badge&logo=apple&logoColor=white" alt="Download Calendar Desk for Mac (free)" height="44"></a>
</p>

<p align="center">
  <a href="https://github.com/manlybeachlabs/calendar-desk/releases"><img src="https://img.shields.io/github/v/release/manlybeachlabs/calendar-desk?include_prereleases&label=latest&color=6450D5" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-blue" alt="macOS 13 or later">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license"></a>
  <img src="https://img.shields.io/badge/price-free-brightgreen" alt="Free">
</p>

<p align="center">
  <img src="docs/images/hero-top.png" width="448" alt="Calendar Desk in the menu bar: the next meeting with its countdown, and the open menu with today's meetings, Join buttons and the documents of a meeting">
</p>

<p align="center"><sub>Early release, open source, not affiliated with Google. Live mode is unofficial: <a href="#read-this-first">read this first</a>.</sub></p>

---

## Why you'll like it

Built for the person with back-to-back calls who keeps a Google Calendar tab open all day just to see what is next.

### Get to every call on time

Your next meeting and the minutes left sit in the menu bar: `Design review in 45m`. While a meeting runs it says `▸ Team standup · 10m left`. Every meeting with a call link gets its own **Join** button, and `⌘J` joins the current or next one. Google Meet, Zoom, Microsoft Teams, Webex, Whereby and GoTo links are found for you.

### See your day at a glance

One click on the menu bar shows today and tomorrow: times, titles and Join buttons, with the meetings you declined left out. Times follow your Mac's 12 or 24 hour setting, and the keyboard and VoiceOver work on every row.

### Everything for the meeting, one click away

The agenda doc, the deck, the Figma file: Drive attachments and links in the description (Google Docs, Sheets, Slides, Figma, Notion, GitHub and others) are listed right under the meeting.

<img src="docs/images/menu-docs.png" width="400" alt="One meeting zoomed in: its Join button and its documents">

### Google Calendar as its own Mac app

Google Calendar gets its own Calendar Desk window, with tabs, its own menus and a Dock icon that shows today's weekday and date (it changes at midnight by itself). Find it in the Dock and with `⌘Tab`, not lost among your browser tabs. A meeting you click opens there, and so does a Google Meet call.

### A calm menu bar when the day is done

No more meetings today? The text goes away and a little beach umbrella takes its place. By night, a moon with stars.

<img src="docs/images/idle-beach.png" width="160" alt="The idle menu bar icon by day: a beach umbrella"> <img src="docs/images/idle-moon.png" width="160" alt="The idle menu bar icon by night: a moon with stars">

### Private, free, and yours to read

It runs on your Mac and talks only to Google, with your own sign-in. There is no Calendar Desk server, no account to make, no subscription and no analytics. The whole app is open source (MIT), so you can read every line. More in [Privacy](#privacy).

## Read this first

**This is an early release.** Expect rough edges, and tell us what you find in an [issue](https://github.com/manlybeachlabs/calendar-desk/issues).

Calendar Desk's live mode is **unofficial**. It does not use Google's Calendar API the way Google documents it. It reads the sign-in of the Calendar Desk window on your Mac and asks the same web endpoint that calendar.google.com uses, signed with your own Google sign-in and with that web app's own key.

- That may conflict with Google's API terms.
- Google can change or block it at any time, so it may stop working.
- You use it at your own risk. Calendar Desk is not affiliated with Google. The name Calendar Desk is the maker's own; "Google Calendar" is a trademark of Google LLC.
- You can switch live mode off at any time: **Live updates** in Settings & More. Its help line: "Your next meetings in the menu bar. Off: no meetings in the menu."

More in [Privacy](#privacy), [Limits](#limits-you-should-know) and [docs/privacy.md](docs/privacy.md).

## Download

**[Download Calendar Desk for Mac](https://github.com/manlybeachlabs/calendar-desk/releases)** (open the newest release and take the `.dmg` file under "Assets"). Needs macOS 13 or later. Works on Apple silicon and Intel Macs.

1. Open the downloaded `CalendarDesk-<version>.dmg`.
2. Drag **Calendar Desk** onto **Applications**.
3. Double-click **Calendar Desk** in Applications. A welcome window opens and a small icon appears in your menu bar. (The first time, macOS may say it could not verify the app: see the steps just below.)

<img src="docs/images/dmg.png" width="540" alt="The Calendar Desk disk image: drag Calendar Desk onto the Applications folder">

**First time you open it:** macOS asks you to approve a new app from the internet once. Until a release is notarized by Apple, that takes a few more clicks, and each release's notes say whether that build is notarized. Nothing is broken.

On macOS 15 and later:

1. Double-click **Calendar Desk**. macOS says it could not verify it. Click **Done** (not Move to Trash).
2. Open **System Settings > Privacy & Security** and scroll to **Security**.
3. Next to "Calendar Desk was blocked", click **Open Anyway**, confirm, then enter your Mac password.
4. Open **Calendar Desk** again.

On macOS 13 and 14: Control-click **Calendar Desk** in Applications, choose **Open**, then **Open** again.
You need an administrator account for this; a standard user has to ask an administrator.
Step by step, with the SHA-256 check: [docs/install.md](docs/install.md).

## First run

The first time Calendar Desk opens, it shows one small window with one button, and the button changes by itself as you go.

<img src="docs/images/first-run.png" width="520" alt="The welcome window: a welcome line, a row of tiles for the tools that will be installed, and one Install button">

1. **Install** (only if something is missing). Live mode needs a few free tools. A row of tiles shows exactly which ones are missing: **Apple Developer Tools**, **Homebrew**, **Firefox PWA** and the **Firefox engine**. Click **Install** and the same window shows a checklist, one progress bar and a small console with what the setup script prints. If macOS asks for your Mac password, it goes straight to macOS. **Cancel** stops it, and **Open in Terminal instead** runs the same script in Terminal. The script is short and you can [read it first](docs/install.md#what-the-install-script-does).
2. **Sign In to Google…** opens the Calendar Desk window. Sign in to Google there. Calendar Desk notices by itself and says you're all set.
3. **You're set.** Your next meeting is in the menu bar. Calendar Desk does not start at login unless you switch **Open at login** on in Settings & More.

Reopen the window any time: **Settings & More…**, then **Set Up Calendar Desk…**.

### What the live mode needs

| You want | You need | Disk |
|---|---|---|
| **Live updates**, and Meet and documents in their own **Calendar Desk window** | [Homebrew](https://brew.sh) (the standard Mac package manager), Apple's Command Line Tools (needed by Homebrew; macOS shows its own installer), Firefox PWA (`firefoxpwa`), and the Firefox engine that Firefox PWA downloads from Mozilla | Command Line Tools about 1 GB, Firefox engine about 530 MB |

The welcome window does not show these sizes, but the setup console prints what it downloads. Calendar Desk installs only what is missing, and only when you click **Install**. To remove it later: `brew uninstall firefoxpwa`, then delete the folder `~/Library/Application Support/firefoxpwa`. More in [docs/install.md](docs/install.md#requirements-and-how-to-remove-them).

### Live mode is the only route in the app

Calendar Desk reads your calendar with your own Google sign-in in the Calendar Desk window. There is no other way in the app to bring in a calendar, and nothing in the app asks you for a private calendar address.

## Settings & More

One page, opened from the menu (`⌘,`) or from the Calendar Desk window's app menu.

<img src="docs/images/settings.png" width="460" alt="The Settings & More page: the app icon, name and version with a What's new link, the Open at login and Live updates switches, the Set Up Calendar Desk button, and links to Manly Beach Labs, X and GitHub">

- **Open at login** (off by default), **Live updates** (on by default, with a help line) and **Set Up Calendar Desk…**.
- The version, with a **What's new** link to the releases page.
- **Made by Manly Beach Labs:** links to the website, X and GitHub.

## How it works, in plain words

1. Calendar Desk turns calendar.google.com into its own Mac app (with the free [Firefox PWA](https://pwasforfirefox.filips.si/) tool), and you sign in to Google there, like in any browser.
2. Every few minutes, the menu bar part reads your next meetings with that same sign-in, from your Mac, straight from Google.
3. It finds the call link and the documents of each meeting and builds the menu. Nothing leaves your Mac except the requests to Google.

The full data flow, for the curious: [docs/how-it-works.md](docs/how-it-works.md).

## Privacy

- Calendar Desk talks to Google from your Mac, with your own sign-in. There is no Calendar Desk server, and nothing is sent to us.
- It has no analytics, no tracking and no crash reporting of its own, and it does not check for updates.
- Live mode reads a temporary copy of the Calendar Desk window's cookie store and sends your Google cookies to Google, the way your browser does. The copy is deleted right away, and cookies are never printed, logged or written anywhere else.
- It keeps a few small files in `~/.config/manly-calendar/`: a calendar address saved earlier (if there is one), a cached public web key, the live-mode pause, a short-lived hash of the pages it just opened (never the address), a log file and a few markers (first run done, your Live updates choice).
- Live mode asks Google at most every 5 minutes, and never when you switch **Live updates** off in Settings & More. After three refusals in a row it pauses for an hour, and says so in the menu.
- The links to Manly Beach Labs in the app (Settings & More page, welcome window, menu bar menu) and in this repo carry a small tag (`utm_`). The tag only travels when you click a link. The app itself sends nothing.

The full list of what is read, stored and sent, and how to check it yourself: [docs/privacy.md](docs/privacy.md).

## Limits you should know

- **Live mode uses Google's web endpoint, not the official Calendar API.** That is why you need no Google Cloud project. It is unofficial: it may conflict with Google's API terms, and Google can change or block it without notice. When that happens Calendar Desk shows a warning until it is updated. Whether this suits Google's terms for your account is for you to judge, and you use it at your own risk.
- It uses the first Google account of the Calendar Desk window. Calendars you switched off in Google Calendar are not shown.
- It shows today and tomorrow. Events you declined and cancelled events are hidden.
- It does not remind you before a meeting yet (see [What's next](#whats-next)).
- Live mode needs Homebrew, Firefox PWA and some free disk space, on a Mac that has none of them (see [First run](#first-run)).
- macOS hides menu bar items that do not fit. If Calendar Desk disappears behind the « chevron, close another menu bar item. More in [docs/troubleshooting.md](docs/troubleshooting.md).

## FAQ

**Is Calendar Desk really free?** Yes. It is free and open source under the MIT license. No subscription, no paid tier, no account.

**Is it from Google?** No. It is an independent project, not affiliated with Google. Live mode is unofficial (see [Read this first](#read-this-first)).

**Do I need a Google Cloud project or an API key?** No. You sign in to Google in the Calendar Desk window, the way you would in a browser, and that is all.

**Why does it install Homebrew and other tools?** Live mode runs Google Calendar as its own Mac app, which needs Firefox PWA, a free open source tool, and Homebrew is the standard way to install it. The welcome window lists exactly what it will install before you click, and the script it runs is in [docs/install.md](docs/install.md#what-the-install-script-does).

**Does it work with Google Workspace accounts?** It works with the account you sign in with. If your organisation blocks sign-in in Firefox, live mode is blocked too.

**Will it remind me before a meeting?** Not yet. Reminders are the first direction on the [roadmap](docs/roadmap.md).

**Can I use several Google accounts?** Not yet: it uses the first account of the Calendar Desk window. Several calendars and accounts are on the [roadmap](docs/roadmap.md).

**Why Firefox PWA and not Chrome?** Google sign-in works in a real browser engine, and Firefox PWA gives each web app its own window, tabs and profile.

**How do I update?** Download the new DMG from the releases page and drag Calendar Desk onto Applications again. Your settings stay.

**How do I remove it?** By hand, in four steps. (1) If you switched on **Open at login**, switch it off in Settings & More first. (2) Choose **Quit Calendar Desk** in the menu bar menu. (3) Drag **Calendar Desk** from Applications to the Trash. (4) Remove the Calendar Desk window, a small separate app in the Applications folder of your home folder: in Terminal run `firefoxpwa site list`, then `firefoxpwa site uninstall <id>` with the id of the one named Calendar Desk (address calendar.google.com; or drag **Calendar Desk** from the Applications folder of your home folder to the Trash). To delete your settings too: `rm -r "$HOME/.config/manly-calendar"`. Homebrew, Firefox PWA and the Firefox engine are kept; [docs/install.md](docs/install.md#uninstall) has every step and [how to remove the tools](docs/install.md#requirements-and-how-to-remove-them).

**Does it work with other calendars?** No. It is built for Google Calendar.

**What happens if Google changes something?** Live mode may stop working. Calendar Desk then shows a warning until it is updated. There is no auto-update: download the new version from the releases page.

**Is there a Windows or Linux version?** No. Calendar Desk is a Mac app. <!-- claim-ok -->

**Something does not work.** Start with [docs/troubleshooting.md](docs/troubleshooting.md), then open an [issue](https://github.com/manlybeachlabs/calendar-desk/issues/new/choose). Never paste cookies or keys into an issue, and change names and titles in screenshots first.

## What's next

Ideas we are working towards, in no fixed order and with no dates. Plans, never promises.

- **Never miss a meeting.** A reminder shortly before each meeting (2 minutes by default, or 0, 1, 5 or 10, or off), a menu bar that gets your attention as a meeting starts, and an optional full-screen notice for the meetings you cannot miss.
- **Several calendars and accounts.** Work and personal side by side.
- **Profiles and AI agents.** Switch between Google accounts like Slack workspaces, and let an AI agent help with your calendar through a small `cdesk` command line tool.
- Planned: an extension mode that reads the calendar page you already have open, so no private API requests are needed (not started, no date).

The whole list, and how to ask for something: [docs/roadmap.md](docs/roadmap.md).

---

## For developers

Calendar Desk is a small Swift package with no third-party dependencies. You need macOS 13+ and the Xcode command line tools (`xcode-select --install`).

```bash
swift build -c release        # build
Tests/run.sh                  # golden-file tests: no network, no Google account
scripts/check-repo.sh         # repo gate: links, tags, secrets, placeholders, shell syntax, claims
scripts/build-release.sh      # universal Calendar Desk.app and dist/CalendarDesk-<version>.dmg
scripts/install.sh            # build and copy Calendar Desk.app into ~/Applications (no launch agent)
```

- **How it works:** [docs/how-it-works.md](docs/how-it-works.md). In live mode the app copies the cookie store of the Calendar Desk window (a Firefox PWA profile), signs requests like the calendar web page does and asks Google's web endpoint for events. Read the data flow there before you decide to build on it.
- **Testing without touching your own data:** the tests run on `Tests/fixtures/sample.ics` with a fake clock (`NEXTCAL_NOW`) and time zone (`NEXTCAL_TZ`). `NEXTCAL_HOME` points the app at a scratch settings folder, and `NEXTCAL_FAKE_DEPS` and `NEXTCAL_FAKE_SESSION` fake the first-run checks, so no software is installed.
- **Command line modes:** `--dump`, `--menu`, `--brand-links`, `--first-run-text`, `--setup-calendar-app [--dry-run]`, `--update-icon`, `--date-icon-check`, `--dock-hook-script`, `--dock-hook-test`, `--launch-table`, `--rename-table`, `--status-lines`, `--settings-text`, `--live-sim`, `--window-table`, `--print-install-script`, `--check-requirements`, `--open-calendar`.
- **How clicks behave (spec and test cases):** [docs/spec-calendar-browsing.md](docs/spec-calendar-browsing.md) and [docs/test-cases-calendar-browsing.md](docs/test-cases-calendar-browsing.md): what a click on a meeting, Join, a document or Open Calendar Desk does in every state of the Calendar window.
- **The Calendar window's menus, settings and Dock icon (test cases):** [docs/test-cases-calendar-window.md](docs/test-cases-calendar-window.md).
- **Contributing:** [CONTRIBUTING.md](CONTRIBUTING.md) has the first steps, the rules and the checks to run. Please read the [Code of Conduct](CODE_OF_CONDUCT.md). Security reports: [SECURITY.md](SECURITY.md). Ideas: [docs/roadmap.md](docs/roadmap.md).
- **Releasing:** [docs/releasing.md](docs/releasing.md).
- **Honest limits:** the Google endpoint is unofficial, may conflict with Google's API terms and can change. Parsing, recurrence, menu text and link extraction are covered by tests. The live Google calls and the windows are checked by hand.

## Credits

- [Firefox PWA](https://pwasforfirefox.filips.si/), the free and open source tool that lets Google Calendar run as its own Mac app.
- [Homebrew](https://brew.sh), which installs it, and Mozilla's Firefox engine underneath.
- Code that follows other open source projects, with its license: [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).

## License

[MIT](LICENSE).

## Made by Manly Beach Labs

Calendar Desk is a free app from [Manly Beach Labs](https://manlybeachlabs.com/?utm_source=calendar-desk&utm_medium=github&utm_campaign=readme&utm_content=website): independent Mac apps. Good software. Better living.
Follow [@manlybeachlabs on X](https://x.com/manlybeachlabs?utm_source=calendar-desk&utm_medium=github&utm_campaign=readme&utm_content=x). More free apps on [manlybeachlabs.com](https://manlybeachlabs.com/?utm_source=calendar-desk&utm_medium=github&utm_campaign=readme&utm_content=apps).

Calendar Desk is an independent project. It is not affiliated with, endorsed by or sponsored by Google LLC.
Google Calendar, Google Meet, Google Docs and Google Drive are trademarks of Google LLC.
