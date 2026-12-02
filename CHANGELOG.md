# Changelog

## 0.2.0

The first public release, marked as an early release: expect rough edges. Calendar Desk is now a free Mac app you can download.

**Read this first:** live mode is unofficial. It uses Google's web endpoint with your own sign-in, may conflict with Google's API terms, may stop working at any time, and you use it at your own risk. The private iCal address is the alternative Google offers.

- **The app is called Calendar Desk.** Early builds were called NextCal. Your settings are copied once to the new folder `~/.config/manly-calendar`; the old folder is never changed or deleted, not even by Uninstall (only these four files are copied: your private address, the saved public web key, the first-run flag and the live-updates choice). Open at login starts off, as always.
- **Install like any Mac app.** Download the DMG from the releases page, drag Calendar Desk onto Applications, open it. A universal build for Apple silicon and Intel, macOS 13 or later. Each release has a SHA-256 file.
- **One welcome window with one button.** If live mode's tools are missing it welcomes you and shows a row of tiles, one for each tool it will install (Homebrew, Apple Developer Tools, Firefox PWA, Firefox), with nothing hidden and no sizes. Click **Install in Terminal** and a Terminal window runs a short, readable script that prints what it downloads; the docs explain why Terminal is used. If the Mac is very low on disk space, the window says "Please free up some space and try again." and offers **Check again**. Then the button becomes **Sign in to Google Calendar**; Calendar Desk notices the sign-in, says "You're set" and closes. Reopen it any time from Settings & About…
- **Use a private calendar address…** in Settings & About: the alternative Google offers, with nothing to install and no sign-in. It can be a few hours behind.
- **Calendar app setup inside Calendar Desk.** The steps of the old shell scripts now run in the app, with no Python. The date icon is drawn by Calendar Desk and refreshed at midnight and when the Mac wakes. Developers can use `CalendarDesk --setup-calendar-app` and `CalendarDesk --update-icon`.
- **Gentler live mode.** At most one refresh every 5 minutes. After three refusals in a row (HTTP 401, 403, 429) it pauses for an hour, uses the private address if you set one, and says so.
- **The Calendar window behaves like an app.** ⌘Q and closing the window ask no question that names Firefox, a crash or a force quit brings no Restore Session page, and the tabs of a normal quit come back. A leftover profile lock never stops it from opening.
- **The Calendar app has its own Dock icon, with today's date.** It starts through its own app file (no Firefox logo) and a small script inside the Calendar app keeps the date on its Dock icon while it runs, so it changes at midnight without a restart. The script lives in the Calendar app's own Firefox profile and can be deleted safely.
- **Calendar Desk is Google Calendar as a Mac app.** Opening Calendar Desk opens the Calendar window with its own Dock icon (today's date); the Calendar app is called "Calendar Desk" in the Dock, Cmd-Tab and its menus (an earlier build named it "Google Calendar": it is renamed once, when it is not running); starting the Calendar app starts the menu bar item; opening Calendar Desk again brings the window forward. Not at login, and not for the settings.
- **Calendar Desk's settings are one click away from the Calendar window.** The menu named after the app has **Calendar Desk Settings…** (⌘,) first, and so does the Dock menu of the Calendar app. It opens **Settings & About**, and starts Calendar Desk first if it is not running. Opening Calendar Desk again while it runs also opens the settings. Only one copy of Calendar Desk runs at a time.
- **The Calendar window looks like an app, not a browser.** The menus say the app's name, History, Bookmarks and Help are gone, File, View and Tools are short, and the browser's buttons (site information, tracking, extensions, menu) are out of the title bar. The browser's own settings are named **Browser Settings (advanced)…** (Tools menu), never open from **Settings…** and are shortened to what a calendar can use, with a line that says where Calendar Desk's settings are.
- **A fun icon when you are done.** With no more meetings today the menu bar shows no text, only a beach umbrella (05:00 to 18:59) or a moon with stars. Every other state is unchanged.
- **One Settings & About page** (menu: **Settings & About…**, `⌘,`). It has **Open at login** (off by default; Calendar Desk never switches it on by itself), **Live updates (unofficial)** (on by default; switch it off and live mode never calls Google), the private calendar address, **Set up Google Calendar…**, and links to Manly Beach Labs, X, GitHub and AI Limiter. These links carry a small `utm_` tag that only travels when you click. **Uninstall Calendar Desk…** is at the bottom: it lists what it removes and asks first (**Move to Trash** or **Cancel**), and removes the Calendar Desk window and its Google sign-in with the app unless you untick that box; your Google account and the installed tools (Homebrew, Firefox PWA, the Firefox engine) are kept.
- **Clicks behave the same everywhere, and are tested.** Join on a Google Meet call opens in the Calendar app; Zoom, Teams, Webex and the other calls open in your default browser. Only web addresses (http and https, at most 4096 characters) are ever opened. With no Calendar app or no Firefox PWA every click opens the default browser instead of being lost. A meeting that began before midnight and is still running stays in the Today list. The rules are written in [docs/spec-calendar-browsing.md](docs/spec-calendar-browsing.md) with a test case for each.
- **Calmer launching.** Fast clicks no longer start the Calendar app twice or pile up tabs: one start at a time (a page asked meanwhile opens once, the latest wins), the same page within 2 seconds opens once, and a freshly started Calendar window comes to the front. The install script brings Apple's tools dialog forward, and the welcome window says "That did not finish. Press Install in Terminal to try again." when a tool is still missing after the script ended.
- **A short menu:** Refresh now, Open Google Calendar, Settings & About…, Quit.
- **New app icon.**
- **Docs:** install guide (with the install script and how to remove the tools), troubleshooting, privacy, release guide and messaging. A `scripts/check-repo.sh` gate and GitHub issue and pull request templates.
- **Removed:** `scripts/setup-calendar-app.sh`, `scripts/date-icon.sh` and `scripts/lib.sh` (now in the app). `scripts/install.sh` only builds Calendar Desk and copies it into `~/Applications`; it no longer sets up a launch agent.

## 0.1.0

First release.

- Menu bar item with the next meeting and a countdown (`▸` while a meeting is running, "No more meetings" when the day is done).
- Today and tomorrow in the menu, upcoming events only. Click an event to open it in the Calendar app (week view, event selected).
- Separate **Join** button for Google Meet, Zoom, Teams, Webex and Whereby links; the call opens in the Calendar app.
- Documents and links of each event (Drive attachments, links in the description) listed under the event.
- Calendar data from the Calendar app's own Google sign-in (no Google Cloud project, no OAuth). Secret iCal address as a fallback.
- `scripts/setup-calendar-app.sh`: calendar.google.com as its own Mac app with tabs, via Firefox PWA.
- `scripts/date-icon.sh`: the app icon shows today's weekday and date.
