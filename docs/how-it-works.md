# How Calendar Desk works

**Read this first.** Live mode (the path after sign-in) is unofficial. It does not use Google's Calendar API through the documented route: it copies the Calendar app's cookies, takes the web client's public key from the calendar page and calls the same web endpoint the page calls. That may conflict with Google's API terms, may stop working at any time, and is used at your own risk. The exact data flow is below so you can judge it.

## Pieces

| Piece | What it is | Where |
|---|---|---|
| Calendar Desk app (Dock icon, windows and menu bar item) | Swift, AppKit; one third-party dependency, Sparkle 2 (MIT), for updates | `apps/macos/Sources/CalendarDesk/` |
| Updates | Sparkle's standard updater: a daily background check of the feed (`appcast.xml` in the release `channels` of this repository; the address is the one constant `UpdateFeed.releaseURL`), Sparkle's own update window, nothing installed before **Install Update**. The feed and every disk image are signed with an Ed25519 key (the public half is `apps/macos/assets/sparkle-public-key.txt`, written into `Info.plist` as `SUPublicEDKey`); `SURequireSignedFeed` refuses an unsigned or changed feed and `SUVerifyUpdateBeforeExtraction` checks the disk image before it is opened. No system profile, user agent `CalendarDesk/<version>`. **Check for updates automatically** is Sparkle's own setting. The framework is embedded in `Contents/Frameworks` and signed inside out by `apps/macos/scripts/build-release.sh` (its XPC services are left out: the app is not sandboxed) | `Updates.swift`, `apps/macos/scripts/build-release.sh` |
| Calendar app | calendar.google.com as a Mac app, made with [Firefox PWA](https://pwasforfirefox.filips.si/). Needed for live mode, the only route in the app | made by Calendar Desk itself (`CalendarSetup.swift`) |
| firefoxpwa (inside the app) | Calendar Desk carries firefoxpwa 2.20.1 ([PWAsForFirefox](https://github.com/filips123/PWAsForFirefox), MPL-2.0): the program is `Calendar Desk.app/Contents/Helpers/firefoxpwa`, its files with its LICENSE and SOURCE.txt are in `Contents/Resources/firefoxpwa`. It is built from source by `apps/macos/scripts/build-firefoxpwa.sh`: a pinned version and SHA-256 of the source archive, a pinned Rust, `Cargo.lock --locked`, and two builds give the same file. One small patch (`apps/macos/scripts/firefoxpwa-patches/macos-shell-loader.patch`) makes firefoxpwa write the starter of the Calendar app file (`~/Applications/Calendar Desk.app`) as a shell script instead of compiling it with `swiftc`, which needs Apple's tools. It is signed with the app, inside out, with the hardened runtime, and goes through Apple's notarization when the release build passes it. Calendar Desk starts it with `FFPWA_SYSDATA` and `FFPWA_EXECUTABLES` pointing into the app. A build of the app without it (a developer build) still uses a Homebrew `firefoxpwa` | `apps/macos/scripts/build-firefoxpwa.sh`, `apps/macos/scripts/firefoxpwa-patches/` |
| Requirements check and install script | Looks for `firefoxpwa` (ours, or a Homebrew one) and the Firefox engine. On a release build only the engine can be missing: the script downloads Mozilla's Firefox, checks its signature and installs it, and runs inside the Welcome window (Terminal is the fallback). Only a developer build without its own `firefoxpwa` also lists Command Line Tools and Homebrew | `Requirements.swift` |
| One app: Calendar Desk | To the person Calendar Desk is Google Calendar as a Mac app: a Dock icon with today's date, its own window and menus, and a menu bar item. Two programs make it. The **Calendar app** (a web app run by firefoxpwa, a real Firefox engine, so Google sign-in just works) owns the window and the Dock icon and is named **Calendar Desk** (an earlier build named it "Google Calendar"; it is renamed once, when it is not running). **Calendar Desk's own program** (`/Applications/Calendar Desk.app`, no Dock icon) owns the menu bar item, the settings and the date icon. They start each other: opening Calendar Desk opens the Calendar window (not at login, not for the settings); starting the Calendar app starts the menu bar program in the background; opening Calendar Desk again while it runs brings the Calendar window to the front. Both show up as "Calendar Desk" in Spotlight; either opens the same app | `CalendarWindowFlow.swift`, `MenuBar.swift`, `CalendarApp.swift` |
| Date icon | The Calendar app's icon, drawn with AppKit in Calendar Desk's own look: a calendar that fills the whole icon: a purple band with the lightning mark and today's weekday, and below it today's day in large digits (no month, so both read at a glance in the Dock). It comes in a light and a dark version and the running app's Dock icon follows your Mac's appearance. It uses none of Google's colours. Calendar Desk refreshes it at midnight, when the Mac wakes and when the Mac switches between light and dark, and also sets the one for your current appearance through `NSWorkspace` so Finder and the Dock show it for the closed app. `CalendarDesk --date-icon-check` measures it | `DateIcon.swift` |
| Dock icon of the running app | A running app's Dock icon can only be changed by that app itself (Apple Calendar and ChatGPT do it from inside). The Calendar app is a Firefox engine, so Calendar Desk puts a short script and the day's picture into its profile (`chrome/user/boot.sys.mjs` and `dock-icon.icns`, the place firefoxpwa provides for user code). The script runs inside the Calendar app, checks the picture every 5 seconds and sets it as the Dock icon. The Calendar app is also started through its own app file, so the Dock shows its own icon and not the Firefox logo | `DockIcon.swift`, `CalendarApp.swift` |
| Menus and settings of the Calendar window | The Calendar window belongs to a Firefox engine, so its menus were Firefox's. The same script in the Calendar app's profile (see the row above) makes them the app's: the application menu has the About item (named for Calendar Desk), **Check for Updates…** right under it (a native menu item added through js-ctypes with a small Objective-C target class; it starts a short-lived copy with `--check-for-updates`, which tells the running one to check), **Settings & More…** (⌘,) and the app's name instead of "Firefox", **Settings & More…** is first in the Dock menu, and History, Bookmarks, Help and most items of File, View and Tools are hidden. **Settings…** never opens Firefox's own page: a settings tab that nobody asked for through **Tools**, **Advanced Browser Settings…** is closed and Calendar Desk's Settings opens instead. A second style file (`chrome/userChrome.css`) takes the browser's buttons out of the window (site information, tracking, extensions, the tab list, the menu button), so what is left is the tab strip. The browser's settings page itself is shortened (a style file in the profile, `chrome/userContent.css`, hides Sync, Home, Search, passwords, languages, AI and Labs and adds one line that says where Calendar Desk's settings are). Calendar Desk's Settings open through `open -b com.manlybeachlabs.calendar` (the running copy opens them; when it is not running it is started with `--show-settings`). Only one copy of Calendar Desk runs: a second copy hands over and quits | `DockIcon.swift` (the script and the style), `MenuBar.swift` (`--show-settings`, one copy, reopen) |
| Welcome, Settings & More, login item | Two small windows for a normal Mac app experience | `FirstRunWindow.swift`, `SettingsWindow.swift`, `Strings.swift`, `LoginItem.swift` |
| Passkey engine | Mozilla's own Firefox, untouched (about 530 MB), kept in `~/Library/Application Support/Calendar Desk/Engine/Firefox.app`. Firefox uses macOS passkeys only when its own program carries Mozilla's Apple entitlement; firefoxpwa re-signs its engine, which drops it. Calendar Desk installs Mozilla's copy from the download of the Welcome window (verified: signature, Team ID 43AQ936H96, entitlement), adds three small files under `Contents/Resources` (firefoxpwa's two start-up files and a policy that turns Firefox's own updater off) and checks that its signature then complains about exactly those three files. firefoxpwa's own engine, `~/Library/Application Support/firefoxpwa/runtime/Firefox.app`, is then made as an APFS clone of it, so on the Mac's usual disk format Firefox is on the disk once (on other formats it is a real copy). The Calendar window starts on it with the same web app and profile (`firefox --class FFPWA-<id> --profile <profile> --pwa <id>`); the app file's starter becomes a short script that opens Calendar Desk. If the engine is missing, older than the profile, unverified, or ended before a window showed, the window opens through firefoxpwa as before. Calendar Desk fetches newer Firefox versions in the background and swaps them in only when the window is closed. `CalendarDesk --engine-status` shows where it stands. The menu bar and Dock name of the window shows "Firefox" while it runs on the engine | `PasskeyEngine.swift`, [spec-passkey-engine.md](spec-passkey-engine.md) |
| Release script | Universal build, firefoxpwa, app bundle, DMG, checksum, optional signing (Rust's `rustup` is needed to build firefoxpwa; `FIREFOXPWA_DIR=<folder>` reuses one built before) | `apps/macos/scripts/build-release.sh` |

The hidden settings folder is still called `~/.config/manly-calendar`, after the app's first working name. It stays as it is so nobody loses their settings; the name you see everywhere else is Calendar Desk.

Users never need Python, Xcode or a copy of this repo. The shell scripts that used to set up the Calendar app are gone; the same steps run inside the app.

## Source files

| File | Role |
|---|---|
| `Brand.swift` | the logo for our windows (light or dark, chosen when drawn) and the purple accent; the artwork is `apps/macos/assets/AppIcon.icns` and `apps/macos/assets/AppIcon-dark.icns`, copied from `shared/brand/calendar-desk/` |
| `main.swift` | command line modes (`--dump`, `--menu`, `--brand-links`, `--first-run-text`, `--settings-text`, `--check-requirements`, `--print-install-script`, `--open-calendar`, `--setup-calendar-app [--dry-run]`, `--update-icon`, `--date-icon-check`, `--dock-hook-script`, `--dock-hook-test`, `--launch-table`, `--rename-table`) and app start |
| `MenuBar.swift` | status item, title text and idle icon, menu building |
| `BrowseTables.swift` | text tables for the tests: the page of each event, where each link goes, what each window state does |
| `RowViews.swift` | event row with its separate Join button (custom menu views) |
| `GoogleSession.swift` | live mode: reads the Calendar app's session, finds the web client key, calls the endpoint |
| `CalendarApp.swift` | opens pages in the Calendar app: focus the window, new tab, restart when it has no window |
| `Requirements.swift` | the requirements check and the `CalendarDesk-install.command` script |
| `CalendarSetup.swift`, `CalendarWindowFlow.swift`, `DateIcon.swift`, `DockIcon.swift` | sets up the Calendar app (create the profile and web app, write the prefs) and draws its date icon |
| `FirstRunWindow.swift`, `Strings.swift` | the welcome window (one screen, one button) and every visible string of it and of the Settings & More page, with word budgets |
| `SettingsWindow.swift` | the Settings & More page: Open at login, Live updates, Set Up Calendar Desk, the Manly Beach Labs links |
| `LoginItem.swift` | Open at login (`SMAppService`, off by default). The app has no uninstall code: removing it is done by hand, see [install.md](install.md#uninstall) |
| `Links+Brand.swift` | `utmURL(...)`: the one function that builds every tagged brand link |
| `Links.swift` | documents and links of an event |
| `ICS.swift`, `Recurrence.swift`, `EventBuilding.swift` | private-address source: iCal parsing, repeat rules, event building |
| `Providers.swift`, `Loading.swift` | sources in priority order, the first that works wins |
| `Model.swift` | event model and the clock (`NEXTCAL_NOW` for tests) |

## Data flow

### Live mode, step by step

This is what `GoogleSession.swift` does on a refresh:

1. **Find the Calendar app.** Reads firefoxpwa's `config.json` and picks the web app whose address contains `calendar.google.com`. That gives the folder of its Firefox profile.
2. **Copy the cookie store.** Copies `cookies.sqlite` (and its `-wal` and `-shm` files) from that profile to a temporary folder (mode 700), opens the copy, and deletes the folder afterwards. It never opens the live database.
3. **Read the cookies.** Selects every unexpired cookie for `.google.com`, `calendar.google.com` and `.calendar.google.com`: names and values, not only the session ones. It keeps the value of `SAPISID` for signing. If there is no `SAPISID`, you are not signed in.
4. **Find the web client key.** Requests `https://calendar.google.com/calendar/u/0/r` with those cookies and a Firefox user agent, and looks in the page for a public API key (`AIza…`). It is the key the calendar web page itself uses. It is cached in `~/.config/manly-calendar/web-api-key.txt` and used for later requests; the page is requested again only when the cached key stops working. A redirect to `accounts.google.com` means the session has expired.
5. **Sign and call.** Requests `https://clients6.google.com/calendar/v3/...` (the calendar list, then the events of each selected calendar for today and the next two days, `singleEvents=true`, so Google expands repeats) with:
   - the cookies from step 3 in the `Cookie` header,
   - `Authorization: SAPISIDHASH <time>_<sha1 of "time SAPISID origin">`, the signature scheme the calendar web page uses,
   - `X-Goog-AuthUser: 0`, `Origin: https://clients6.google.com`, `X-Origin: https://calendar.google.com`, `Referer: https://calendar.google.com/`,
   - a Firefox `User-Agent` (so the request looks like the Calendar app's own browser; Calendar Desk does not identify itself),
   - the web client key as the `key` parameter.
6. **Use the answer.** Events you declined, cancelled events and working-location entries are dropped. Cookies and keys are never printed or logged.

In plain words: Calendar Desk acts as the Calendar web page would, with the credentials of that page, to read only your own calendar. It is not an official client, it uses another client's key and signs in the name of your browser session, and Google's API terms do not allow that route. That is why the README says so first.

### Gentle polling and stopping

- **Live updates** is a switch on the Settings & More page, on by default. When it is off, live mode never calls Google: an address saved by an earlier build is used if there is one, and otherwise the status line says "Live updates are off.", with **Turn On Live Updates** right under it. The choice is stored in the settings folder.
- Live mode asks Google at most every 5 minutes, and opening the menu does not trigger more than one refresh a minute.
- After 3 refusals in a row (HTTP 401, 403 or 429) live mode pauses for 1 hour, uses a saved iCal address if there is one, and shows one plain line in the menu. There are no retry storms.

### Source order

`Loading.swift` asks the sources in order: live mode first, a saved iCal address second (the app no longer has a way to add one). The first that succeeds wins. They are not merged: a stale iCal feed would bring back events that were deleted in Google. With no Calendar app set up, only a saved address can be used.

### From events to the menu

1. `Links.swift` collects attachments and links from the description and location. Call links and calendar pages are excluded because they have their own buttons; `google.com/url?q=` redirects are unwrapped.
2. `MenuBar.swift` filters to upcoming events, builds the title and the menu, and refreshes on the schedule above (the title every 20 seconds).

### Planned

An extension mode that reads the calendar page you already have open, so no private API requests are needed. Not started, no date. It is a plan, not a promise.

## The menu bar item

![Part of the menu: Planning review with its Join button and its documents](images/menu-docs.png)

- The item shows a one-colour outline of the Calendar Desk logo (a calendar with a lightning bolt), drawn in code as a template image so it follows light, dark and tinted menu bars.
- A running meeting shows `▸ title · minutes left`; the next meeting shows `title · minutes`.
- "Set up" (until the Welcome window's set-up is finished), "Not connected" and "Loading…" are shown as text.
- **Idle:** when events have loaded and nothing is running or upcoming today, the item has no text, only a template image (so it follows light, dark and tinted menu bars): `beach.umbrella.fill` from 05:00 to 18:59 and `moon.stars.fill` otherwise. The tooltip says "No more meetings today". The rule is a small pure function that uses `now()`, so tests can fake the time.
- On a short screen the menu drops document rows, then the last meetings (one row "N more meetings today" or "N more meetings tomorrow" opens that day in the Calendar window); the foot from Refresh Now to Quit is never cut.
- The menu footer: Refresh Now (`⌘R`), Open Calendar Desk (`⌘O`), Settings & More… (`⌘,`), then Visit Manly Beach Labs, Follow Manly Beach Labs on X and View Calendar Desk on GitHub, then Quit Calendar Desk (`⌘Q`). Everything else lives on the Settings & More page (below).

## The welcome window

One window, one primary button, chosen automatically by a requirements check that runs when the window opens and every 2 seconds while it is open:

1. **Requirements missing** (on a release build: the Firefox engine folder; on a developer build also Homebrew, Command Line Tools or `firefoxpwa`): the whole window is Calendar Desk's purple gradient (brighter in light mode, deeper in dark mode, drawn by `WelcomeLook.swift`; the window itself is always drawn dark, so text and controls are light on the purple), the app icon, one big line "Welcome to Calendar Desk!", one small line ("First, one free download: Firefox, from Mozilla." when only the engine is missing, "First, a few free tools." otherwise) and the button **Install** (a white pill sized to its label, the default button: Return presses it). While a spinner note shows (waiting for the sign-in, preparing the Calendar window) it replaces the small line, so there is never more than one. Only on a developer build with more than one item missing, a centred row of 32 pt tiles (our own drawing, never the real logo) with each item's name and a one-line caption, then one line of small print, shows what will be installed; the tiles are built from the check result, so they are exactly the missing items. Steps change with a short fade (none with Reduce Motion). Nothing is collapsed and the window shows no sizes. In the Terminal fallback the window reads the script's step marker every 2 seconds, ticks the finished tile (developer build) and the button is **Show Terminal**; when the script stopped it says the reason the script wrote (one line each for `network`, `mozilla`, `disk`, `runtime` and `stopped`, and for a developer build `admin`, `admin-cancelled`, `clt-cancelled`, `clt-timeout`, `brew` and `pwa`, or the plain default; a note says the setup log in the settings folder shows what went wrong for `runtime` and the default), and when Calendar Desk runs from the disk image it says "Drag Calendar Desk to Applications first, then open it from there." with no button. If free space on the system volume is below about 2 GB, the window shows "Your Mac is almost out of space." and **Open Storage Settings…**, and moves on by itself when there is room. The button writes `Calendar Desk Setup.command` (mode 755) into the settings folder and runs it in the **installing stage** of the same window: `SetupConsole.swift` starts `bash` on a pseudo-terminal (`openpty` and `posix_spawn`, new session; `TERM=dumb`) and shows its output in a read-only pane (carriage returns rewrite the line, escape sequences are removed, the last 2000 lines are kept). The script tells the window what it is doing on a second channel, file descriptor 3, with machine lines (`@@step`, `@@percent`, `@@done`, `@@fail`), so a half-written output line is never mixed with them; the window draws one status line and one slim bar from them (and a checklist when more than one item is installed) (the bar follows the download of Mozilla's Firefox, about 167 MB, resumed after a dropped connection and checked against Mozilla's signature before use). The download waits in `~/Library/Caches/CalendarDesk` and is deleted after the install. A developer build that lists Apple's tools or Homebrew also shows a **Mac password** field when the pseudo-terminal has echo off, and macOS's own password window for the administrator steps; a release build asks for no password. **Cancel** sends Ctrl-C, then SIGTERM to the process group after 2 seconds, then SIGKILL. **Open in Terminal instead** stops the run and opens the same script in Terminal (descriptor 3 is closed there; the script skips the machine lines and prints a one-line text bar for the download). The app never installs anything on its own.
2. **Requirements ready, not signed in:** the button becomes **Sign In to Google…** (the "unofficial" notice is in the README and docs, not in the app). It sets up the Calendar app if needed, opens its window on Google's sign-in page, and polls the Calendar app's session every 2 seconds until it sees the sign-in.
3. **Signed in:** "You're all set. Calendar Desk is in your Dock, your next meeting in the menu bar." with a **Done** button; the window stays until you click it. Nothing is switched on in the background: Open at login stays off unless you turn it on in Settings & More.

The check only looks at what exists (our own `firefoxpwa` in the app, else one in `/opt/homebrew/bin` or `/usr/local/bin`; the runtime folder of firefoxpwa; and, only without any `firefoxpwa`, `brew` and `xcode-select -p`). The script's header lists the same items as the window. Errors are one plain line in the window; details go to `manly-calendar.log` in the settings folder. Every visible string lives in `Strings.swift`, and `--first-run-text` prints them per state with word counts; the tests fail when the budget (45 visible words in the install states, 32 in the sign-in states, 20 in the last) is exceeded.

## The Settings & More page

One window, no tabs, opened from the menu item **Settings & More…** (`⌘,`). Every string is in `Strings.swift`, with a budget of 70 visible words besides button and toggle labels, and none contains a path.

1. Header: app icon, "Calendar Desk", "Version <x> · Free and open source (MIT)" (the version comes from the app bundle; "dev build" when not bundled).
2. **Settings:** the toggle **Open at login** (off by default, `SMAppService`, nothing switches it on by itself); the toggle **Live updates** (on by default) with the grey help line "Your next meetings in the menu bar. Off: no meetings in the menu."; the button **Set Up Calendar Desk…** (reopens the welcome window, which never repeats finished work).
3. **Made by Manly Beach Labs:** "More free apps for your Mac." and the buttons Website, Follow on X and GitHub. All three are built by `utmURL` with `utm_campaign=settings`.

There is no button to add a private calendar address, no footer line and no uninstall button. The menu bar menu has the same three links after **Settings & More…** (Visit Manly Beach Labs, Follow Manly Beach Labs on X, View Calendar Desk on GitHub; `utm_campaign=menu`). The code that reads a saved address (`ics-url.txt`) stays, so an address saved earlier still works, but the app never asks for one. Uninstalling is done by hand: [install.md](install.md#uninstall).

## Setting up the Calendar app

`CalendarSetup.swift`, with no Python:

1. Find `firefoxpwa`: the one inside the app (`Contents/Helpers`), else a Homebrew one (`/opt/homebrew/bin`, `/usr/local/bin`).
2. Create a profile of its own. The shared "Default" profile of firefoxpwa is not initialised and fails with "Profile Missing".
3. Install the web app. calendar.google.com has no web app manifest, so Calendar Desk supplies one as a `data:` URL.
4. Write the profile prefs: tabs mode on, links open in a new tab of the existing window (`firefoxpwa.launchType = 1`), and the window behaves like an app: ⌘Q and closing ask nothing, a crash or `kill` brings no Restore Session page, and the tabs of a normal quit come back. A cold start happens only when no Calendar process runs, even if a stale profile lock is left; a second copy is never started. If the window is not on screen 15 seconds after a start, that is written to `calendar-open.log` in the settings folder.
5. Start the app once and set the date icon.

It is idempotent: running it again only re-applies the settings. Developers can run it from the command line: `CalendarDesk --setup-calendar-app` (add `--dry-run` to print the steps and commands without running them), and `CalendarDesk --update-icon` for the icon.

## Opening things in the Calendar app

`openInCalendarApp(url)` in `CalendarApp.swift`:

- no URL: if the app's window exists it is brought to the front, otherwise the app is started.
- URL: `firefoxpwa site launch --direct-launch <id> --url <url>` hands it to the running instance. The profile setting
  `firefoxpwa.launchType = 1` makes that a new tab of the existing window.
- the process can be alive without a window (all windows closed); firefoxpwa cannot open one again, so the process is restarted.
- with no Calendar app set up, links open in the default browser.

Event links use `calendar.google.com/calendar/u/0/r/week/<year>/<month>/<day>?eid=<event id>`, which shows that week with the event selected.

## Things learned the hard way

- The shared "Default" profile of firefoxpwa is not initialised: the app fails with "Profile Missing". Setup makes a profile of its own.
- calendar.google.com has no web app manifest, so firefoxpwa cannot install it from the page; setup supplies one as a `data:` URL.
- Reading cookies with the right host rules matters: mixing cookies of different hosts makes Google redirect to the sign-in page.
- The web endpoint rejects requests whose `Origin` header does not match; the working combination is `Origin: https://clients6.google.com` with `X-Origin: https://calendar.google.com`.
- macOS hides status items that do not fit in the menu bar, so the title is kept short and the idle state has no text at all.
- The web endpoint is unofficial. It can change without notice.

## Environment variables (tests and development)

| Variable | Effect |
|---|---|
| `NEXTCAL_NOW` | fake the current time (ISO 8601) |
| `NEXTCAL_TZ` | fix the time zone (for example `Europe/Berlin`) |
| `NEXTCAL_ICS_FILE` | use only this ICS file or address as the source |
| `NEXTCAL_ICS_FILES` | made-up accounts: `path\|Calendar\|address\|#rrggbb[\|calendar id];...`, one file per calendar of the account with that address (overrides `NEXTCAL_ICS_FILE`) |
| `NEXTCAL_APPEARANCE` | `light` or `dark`: the app's own appearance, for pictures (the Mac's setting is untouched) |
| `NEXTCAL_ALLOW_CAPTURE` | `1` lets screenshots see the reminder windows (they are hidden from screen sharing otherwise) |
| `NEXTCAL_ALLOW_ANY_ICS` | accept any address as the iCal source (tests) |
| `NEXTCAL_HOME` | use this folder instead of `~/.config/manly-calendar` |
| `NEXTCAL_OPEN_LOG` | write the URLs and files the app would open to this file instead of opening them |
| `NEXTCAL_PROFILE_DIR` | use this Firefox PWA profile folder |
| `NEXTCAL_FIREFOXPWA` | use this `firefoxpwa` program instead of searching for it (`none` pretends it is missing) |
| `NEXTCAL_BREW` | use this `brew` program (tests) |
| `NEXTCAL_PWA_DIR` | use this folder instead of firefoxpwa's data folder |
| `NEXTCAL_APPS_DIR` | put the Calendar app's `.app` bundle in this folder instead of `~/Applications` |
| `NEXTCAL_FAKE_DEPS` | force the requirements check: `ready`, `missing`, or `missing:brew,clt,firefoxpwa,runtime` (any subset). No software is installed |
| `NEXTCAL_FAKE_DEPS_FILE` | read the fake check result from this file, so a test can change it while the app runs |
| `NEXTCAL_FAKE_WELCOME` | open the Welcome window at one stage: with `NEXTCAL_FAKE_DEPS=missing:...` `install`, `install:error`, `installFailed:<reason>` (for example `installFailed:admin-cancelled`), `installing` (runs `NEXTCAL_FAKE_SETUP`), `waiting` or `lowSpace`; with `NEXTCAL_FAKE_DEPS=ready` `signIn`, `signIn:error`, `preparing[:<part>\|again]`, `watching`, `stillWaiting`, `flash` or `done`; `moveFirst` with either. No real installer is run |
| `NEXTCAL_FAKE_FREE_SPACE` | `low` or `ok`: fake the free-space check of the welcome window (tests) |
| `NEXTCAL_FAKE_SESSION` | pretend the Calendar app is signed in (tests of the welcome window) |
| `NEXTCAL_NO_LOGIN_ITEM` | never register a scratch copy as a login item |
| `NEXTCAL_DEBUG` | log the status item frame |

## Tests

`apps/macos/Tests/run.sh` runs `--dump`, `--menu`, `--brand-links`, `--first-run-text`, `--settings-text` and others against `shared/tests/fixtures/sample.ics` with a fake clock and time zone and compares
the output with `shared/tests/expected/`. The fixture covers repeat rules (weekly, monthly "first Tuesday", count), a moved occurrence,
an excluded date, UTC and zoned times, all-day events, cancelled events, and links in plain text, HTML, attachments and redirects.
The idle icon rule, every brand link, the text of the welcome window per state and of the Settings & More page (with its word budget) and the header and run of the install script (in a sandbox with fake `brew`, `firefoxpwa` and `open`) have golden files, so a change shows up in a diff. No test installs anything or touches your settings, your Applications folder or your Firefox PWA data.

Browsing has its own fixtures (`shared/tests/fixtures/browse.ics`, `empty.ics`) and checks: the page each event opens, where each link goes, what each state of the Calendar window does, and the menu at several times of day. `NEXTCAL_OPEN_LOG` records the page instead of opening it, and `--click-all` clicks every row of a menu. See [docs/test-cases-calendar-browsing.md](test-cases-calendar-browsing.md).

`scripts/check-repo.sh` checks the repo itself: no personal data or secrets, no internal or agent files, relative links and images that resolve, `utm_` links that follow the convention, no placeholders, shell syntax.
