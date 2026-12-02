# Calendar Desk

[![Platform](https://img.shields.io/badge/platform-macOS%2013%2B-blue.svg)](https://apple.com/macos)
[![License](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)
[![Release](https://img.shields.io/github/v/release/manlybeachlabs/calendar-desk?include_prereleases&color=purple)](https://github.com/manlybeachlabs/calendar-desk/releases)

## Google Calendar on your desk.

Calendar Desk puts your Google Calendar in its own Mac window, with today's date on its Dock icon, and your next meeting in the menu bar with a one-click Join. Free and open source, from Manly Beach Labs.

**[Download for Mac](#download)** · early release, and live mode is unofficial: [read this first](#read-this-first).

![Calendar Desk in the menu bar: the next meeting with its countdown, and the open menu with Join buttons and documents](docs/images/hero.png)

- **Always in view.** Your next meeting and the minutes left sit in the menu bar. Join the call in one click.
- **Everything for the call.** The documents and links of a meeting are one click away, under the meeting.

  ![One meeting zoomed in: its Join button and its documents](docs/images/menu-docs.png)
- **Quiet when you are done.** No more meetings today? A little beach umbrella replaces the text (a moon at night).

  ![The idle menu bar icon by day: a beach umbrella](docs/images/idle-beach.png)

Your Google Calendar in its own Mac window, with your next meeting in the menu bar: join a meeting in one click and open its documents. No subscription, no extra account, no Google Cloud project.

## Read this first

**This is an early release.** Expect rough edges, and tell us what you find in an [issue](https://github.com/manlybeachlabs/calendar-desk/issues).

Calendar Desk's live mode is **unofficial**. It does not use Google's Calendar API the way Google documents it. It reads the sign-in of the Calendar Desk window on your Mac and asks the same web endpoint that calendar.google.com uses, signed with your own Google sign-in and with that web app's own key.

- That may conflict with Google's API terms.
- Google can change or block it at any time, so it may stop working.
- You use it at your own risk. Calendar Desk is not affiliated with Google. The name Calendar Desk is the maker's own; "Google Calendar" is a trademark of Google LLC.
- You can switch live mode off at any time: **Live updates (unofficial)** in Settings & More. Its help line says the same in one sentence: "Asks Google's web service with your sign-in. May stop working. Off: no meetings in the menu."

More in [Privacy](#privacy), [Limits](#limits-you-should-know) and [docs/privacy.md](docs/privacy.md).

## Download

**[Download Calendar Desk for Mac](https://github.com/manlybeachlabs/calendar-desk/releases)** (open the newest release and take the `.dmg` file under "Assets"). Needs macOS 13 or later. Works on Apple silicon and Intel Macs.

1. Open the downloaded `CalendarDesk-<version>.dmg`.
2. Drag **Calendar Desk** onto **Applications**.
3. Double-click **Calendar Desk** in Applications. A welcome window opens and a small icon appears in your menu bar. (The first time, macOS may say it could not verify the app: see the steps just below.) Calendar Desk is free; the live mode needs some free tools that the welcome window installs for you (see [First run](#first-run)).

![The Calendar Desk disk image: drag Calendar Desk onto the Applications folder](docs/images/dmg.png)

**First time you open it:** macOS asks you to approve a new app from the internet once. Until a release is notarized by Apple, that takes a few more clicks, and each release's notes say whether that build is notarized. Nothing is broken.

On macOS 15 and later:

1. Double-click **Calendar Desk**. macOS says it could not verify it. Click **Done** (not Move to Trash).
2. Open **System Settings > Privacy & Security** and scroll to **Security**.
3. Next to "Calendar Desk was blocked", click **Open Anyway**, confirm, then enter your Mac password.
4. Open **Calendar Desk** again.

On macOS 13 and 14: Control-click **Calendar Desk** in Applications, choose **Open**, then **Open** again.
You need an administrator account for this; a standard user has to ask an administrator.
Step by step, with the SHA-256 check: [docs/install.md](docs/install.md).

## What you get

- **Your next meeting in the menu bar.** Title and countdown (`Planning review in 12m`). While a meeting runs the menu says `▸ Planning review · 10m left`.
- **A fun icon when you are done for the day.** No more meetings today? The text goes away and a beach umbrella appears (a moon by night). Your menu bar stays calm.
- **A Join button on every call.** Google Meet, Zoom, Microsoft Teams, Webex, Whereby and GoTo links get their own button. `⌘J` joins the current or next meeting.
- **Documents and links of each event.** Drive attachments and links in the description (Google Docs, Sheets, Slides, Figma, Notion, GitHub and others) are listed under the event.
- **Calendar as its own Mac app.** Google Calendar gets its own window, Dock icon and tabs, and an icon that shows today's weekday and day number, also in the Dock while the app is open: it changes at midnight by itself.
- **One Settings & More page.** Open at login (off until you switch it on), Live updates, Set Up Calendar Desk and the links to Manly Beach Labs are all in one place. To remove Calendar Desk, see [How do I remove it?](#faq).
- **Free and open source (MIT).** It runs on your Mac and has no analytics. See [Privacy](#privacy).

When nothing is left today, the menu bar shows a picture instead of text. By night it is a moon with stars:

![The idle menu bar icon by night: a moon with stars](docs/images/idle-moon.png)

**Settings & More** is one page, opened from the menu (`⌘,`). It holds the settings and the way to find the people behind Calendar Desk:

![The Settings & More page: the app icon, name and version with a What's new link, the Open at login and Live updates switches, the Set Up Calendar Desk button, and links to Manly Beach Labs, X and GitHub](docs/images/settings.png)

- **Top:** the icon, the name, the version and a **What's new** link.
- **Settings:** **Open at login** (off by default), **Live updates (unofficial)** (on by default, with a help line) and **Set Up Calendar Desk…**.
- **Made by Manly Beach Labs:** "More free apps for your Mac." and buttons for the website, X and GitHub.

The menu bar menu has the same links after **Settings & More…**: **Visit Manly Beach Labs**, **Follow Manly Beach Labs on X** and **View Calendar Desk on GitHub**.

## First run

The first time Calendar Desk opens, it shows one small window with one button. The button changes by itself as you go:

![The welcome window: a welcome line, a row of tiles for the tools that will be installed, and one Install button](docs/images/first-run.png)

1. **Welcome, the button, and a row of small tiles** (only if something is missing). The window says "First, a few free tools." The first thing under it is the big button, **Install**, with the note "macOS asks for your password to install Apple's tools and Homebrew. Calendar Desk never sees it." (said before you press it; only the tools that are missing are named; nothing about a password when only Firefox PWA or the engine is missing) Below the button, a row of small tiles shows each tool that is missing, so you see exactly what will be installed and nothing else: **Apple Developer Tools** ("From Apple"), **Homebrew** ("Installs Mac tools"), **Firefox PWA** ("Calendar window") and **Firefox engine** ("From Mozilla"). The tiles are our own drawings, not the tools' logos. The button switches the same window to an installing stage, like a classic setup program: a checklist of the missing tools, one progress bar with a percent, one plain status line, and a small console that shows what the setup script prints, live (**Hide details** folds it away). If macOS asks for your Mac password, a **Mac password** field appears under the console; the password goes straight to macOS and nothing keeps it. **Cancel** stops the setup, and **Open in Terminal instead** runs the same script in a Terminal window. Closing the window does not stop the setup; opening it again from the menu shows the same stage. The Firefox engine downloads in the background while the other tools install, and a dropped connection resumes where it stopped. The script is short and you can read it first ([docs/install.md](docs/install.md#what-the-install-script-does)). If something did not finish, it says why in one line (for example "No internet connection. Connect and try again.") and offers the button again. If your Mac is almost out of space, it says so, offers **Open Storage Settings…**, and carries on by itself when there is room.
2. **Sign In to Google…** Calendar Desk makes Google Calendar a separate Mac app (using [Firefox PWA](https://pwasforfirefox.filips.si/)) and opens its window. Sign in to Google there. Calendar Desk notices by itself, and the window says "You're all set." with a **Done** button. Until you finish this step the menu bar says "Set up", and opening Calendar Desk brings the window back.
3. **You're set.** Your next meeting is in the menu bar. Calendar Desk does not start at login unless you switch **Open at login** on in Settings & More.

Reopen the window any time: **Settings & More…**, then **Set Up Calendar Desk…**.

### What the live mode needs

| You want | You need | Disk |
|---|---|---|
| **Live updates**, and Meet and documents in their own **Calendar Desk window** | [Homebrew](https://brew.sh) (the standard Mac package manager), Apple's Command Line Tools (needed by Homebrew; macOS shows its own installer), Firefox PWA (`firefoxpwa`), and the Firefox engine that Firefox PWA downloads from Mozilla | Command Line Tools about 1 GB, Firefox engine about 530 MB |

The welcome window does not show these sizes, but the setup console prints what it downloads. Calendar Desk installs only what is missing, and only when you click **Install**. To remove it later: `brew uninstall firefoxpwa`, then delete the folder `~/Library/Application Support/firefoxpwa`. More in [docs/install.md](docs/install.md#requirements-and-how-to-remove-them).

### Live mode is the only route in the app

Calendar Desk reads your calendar with your own Google sign-in in the Calendar Desk window. There is no other way in the app to bring in a calendar, and nothing in the app asks you for a private calendar address.

## Privacy

- Calendar Desk talks to Google from your Mac, with your own sign-in. There is no Calendar Desk server.
- It has no analytics, no tracking and no crash reporting of its own, and it does not check for updates.
- Live mode reads a temporary copy of the Calendar Desk window's cookie store and sends your Google cookies to Google, the way your browser does. The copy is deleted right away, and cookies are never printed, logged or written anywhere else.
- It keeps a few small files in `~/.config/manly-calendar/`: a calendar address saved earlier (if there is one), a cached public web key, the live-mode pause, a short-lived hash of the pages it just opened (never the address), a log file and a few markers (first run done, your Live updates choice).
- Live mode asks Google at most every 5 minutes, and never when you switch **Live updates (unofficial)** off in Settings & More. After three refusals in a row it pauses for an hour, and says so in the menu.
- The links to Manly Beach Labs in the app (Settings & More page, welcome window, menu bar menu) and in this repo carry a small tag (`utm_`). The tag only travels when you click a link. The app itself sends nothing.

The full list of what is read, stored and sent, and how to check it yourself: [docs/privacy.md](docs/privacy.md).

## Limits you should know

- **Live mode uses Google's web endpoint, not the official Calendar API.** That is why you need no Google Cloud project. It is unofficial: it may conflict with Google's API terms, and Google can change or block it without notice. When that happens Calendar Desk shows a warning until it is updated. Whether this suits Google's terms for your account is for you to judge, and you use it at your own risk.
- It uses the first Google account of the Calendar Desk window. Calendars you switched off in Google Calendar are not shown.
- It shows today and tomorrow. Events you declined and cancelled events are hidden.
- Live mode needs Homebrew, Firefox PWA and some free disk space, on a Mac that has none of them (see [First run](#first-run)).
- macOS hides menu bar items that do not fit. If Calendar Desk disappears behind the « chevron, close another menu bar item. More in [docs/troubleshooting.md](docs/troubleshooting.md).

## FAQ

**Is Calendar Desk really free?** Yes. It is free and open source under the MIT license.

**Is it from Google?** No. It is an independent project, not affiliated with Google. Live mode is unofficial (see [Read this first](#read-this-first)).

**Why does it install Homebrew and other tools?** Live mode runs Google Calendar as its own Mac app, which needs Firefox PWA, a free open source tool, and Homebrew is the standard way to install it. The welcome window lists exactly what it will install before you click, and the script it runs is in [docs/install.md](docs/install.md#what-the-install-script-does).

**Does it work with Google Workspace accounts?** It works with the account you sign in with. If your organisation blocks sign-in in Firefox, live mode is blocked too.

**Why Firefox PWA and not Chrome?** Google sign-in works in a real browser engine, and Firefox PWA gives each web app its own window, tabs and profile.

**How do I update?** Download the new DMG from the releases page and drag Calendar Desk onto Applications again. Your settings stay.

**How do I remove it?** By hand, in four steps. (1) If you switched on **Open at login**, switch it off in Settings & More first. (2) Choose **Quit Calendar Desk** in the menu bar menu. (3) Drag **Calendar Desk** from Applications to the Trash. (4) Remove the Calendar Desk window, a small separate app in the Applications folder of your home folder: in Terminal run `firefoxpwa site list`, then `firefoxpwa site uninstall <id>` with the id of the one named Calendar Desk (address calendar.google.com; or drag **Calendar Desk** from the Applications folder of your home folder to the Trash). To delete your settings too: `rm -r "$HOME/.config/manly-calendar"`. Homebrew, Firefox PWA and the Firefox engine are kept; [docs/install.md](docs/install.md#uninstall) has every step and [how to remove the tools](docs/install.md#requirements-and-how-to-remove-them).

**Does it work with other calendars?** No. It is built for Google Calendar.

**What happens if Google changes something?** Live mode may stop working. Calendar Desk then shows a warning until it is updated. There is no auto-update: download the new version from the releases page.

**Is there a Windows or Linux version?** No. Calendar Desk is a Mac app. <!-- claim-ok -->

**Something does not work.** Start with [docs/troubleshooting.md](docs/troubleshooting.md), then open an [issue](https://github.com/manlybeachlabs/calendar-desk/issues). Never paste cookies or keys into an issue, and change names and titles in screenshots first.

---

## For developers

Calendar Desk is a small Swift package with no third-party dependencies. You need macOS 13+ and the Xcode command line tools (`xcode-select --install`).

```bash
swift build -c release        # build
Tests/run.sh                  # golden-file tests: no network, no Google account
scripts/check-repo.sh         # repo gate: links, tags, secrets, placeholders, shell syntax
scripts/build-release.sh      # universal Calendar Desk.app and dist/CalendarDesk-<version>.dmg
scripts/install.sh            # build and copy Calendar Desk.app into ~/Applications (no launch agent)
```

- **How it works:** [docs/how-it-works.md](docs/how-it-works.md). In live mode the app copies the cookie store of the Calendar Desk window (a Firefox PWA profile), signs requests like the calendar web page does and asks Google's web endpoint for events. Read the data flow there before you decide to build on it.
- **Testing without touching your own data:** the tests run on `Tests/fixtures/sample.ics` with a fake clock (`NEXTCAL_NOW`) and time zone (`NEXTCAL_TZ`). `NEXTCAL_HOME` points the app at a scratch settings folder, and `NEXTCAL_FAKE_DEPS` and `NEXTCAL_FAKE_SESSION` fake the first-run checks, so no software is installed.
- **Command line modes:** `--dump`, `--menu`, `--brand-links`, `--first-run-text`, `--setup-calendar-app [--dry-run]`, `--update-icon`, `--date-icon-check`, `--dock-hook-script`, `--dock-hook-test`, `--launch-table`, `--rename-table`, `--menu`, `--status-lines`, `--settings-text`, `--live-sim`, `--window-table`, `--print-install-script`, `--check-requirements`, `--open-calendar`.
- **How clicks behave (spec and test cases):** [docs/spec-calendar-browsing.md](docs/spec-calendar-browsing.md) and [docs/test-cases-calendar-browsing.md](docs/test-cases-calendar-browsing.md): what a click on a meeting, Join, a document or Open Calendar Desk does in every state of the Calendar window.
- **The Calendar window's menus, settings and Dock icon (test cases):** [docs/test-cases-calendar-window.md](docs/test-cases-calendar-window.md): where Calendar Desk's settings are, what the Calendar Desk window's menus show and how each is checked.
- **Releasing:** [docs/releasing.md](docs/releasing.md).
- **Contributing:** [CONTRIBUTING.md](CONTRIBUTING.md). Please read the [Code of Conduct](CODE_OF_CONDUCT.md). Security reports: [SECURITY.md](SECURITY.md).
- **Planned:** an extension mode that reads the calendar page you already have open, so no private API requests are needed (not started, no date). It is a plan, not a promise.
- **Honest limits:** the Google endpoint is unofficial, may conflict with Google's API terms and can change. Parsing, recurrence, menu text and link extraction are covered by tests. The live Google calls and the windows are checked by hand.

## License

[MIT](LICENSE).

## Made by Manly Beach Labs

Calendar Desk is a free app from [Manly Beach Labs](https://manlybeachlabs.com/?utm_source=calendar-desk&utm_medium=github&utm_campaign=readme&utm_content=website): independent Mac apps. Good software. Better living.
Follow [@manlybeachlabs on X](https://x.com/manlybeachlabs?utm_source=calendar-desk&utm_medium=github&utm_campaign=readme&utm_content=x). More free apps on [manlybeachlabs.com](https://manlybeachlabs.com/?utm_source=calendar-desk&utm_medium=github&utm_campaign=readme&utm_content=apps).

Calendar Desk is an independent project. It is not affiliated with, endorsed by or sponsored by Google LLC.
Google Calendar, Google Meet, Google Docs and Google Drive are trademarks of Google LLC.
