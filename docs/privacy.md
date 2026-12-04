# Privacy

Short version: Calendar Desk runs on your computer and talks only to Google, with your own sign-in. There is no Calendar Desk server, no account, no analytics and no tracking. This page lists what it reads, stores and sends, and how you can check that yourself.

**Read this first.** Calendar Desk's live mode is unofficial: it uses Google's web endpoint with your own sign-in and the Calendar web app's own key, may conflict with Google's API terms, may stop working at any time, and you use it at your own risk. See the [README](../README.md#read-this-first).

## What Calendar Desk reads

| What | Why | When |
|---|---|---|
| The Calendar Desk window's profile (a Firefox PWA profile): its list of web apps and a **temporary copy** of its cookie store | To use the same Google sign-in as the Calendar Desk window, so no extra login or Google Cloud project is needed | Live mode only, on every refresh. The copy is deleted right away |
| All `google.com` cookies in that copy (names and values), including your session cookies | To send them to Google the way your browser does, and to sign the request the way the calendar web page does | Live mode only. Cookies are never printed, logged or written to another file |
| The calendar web page (calendar.google.com) | To find the web client's public key, if it is not cached yet | Live mode only |
| Your calendar events (titles, times, call links, attachments, links) | To build the menu | At most every 5 minutes, and on **Refresh Now** |
| Whether firefoxpwa and the Firefox engine are there (a few file and folder checks) | To show the first-run window the right button | While the welcome window is open |

Calendar Desk asks for read-only data: calendars, events, attachments and links. It never changes your calendar.

## What Calendar Desk stores

Everything is in `~/.config/manly-calendar/` (folder mode 700) on your Mac:

| File | Content |
|---|---|
| `web-api-key.txt` | The public web key of calendar.google.com (the page itself includes it) |
| `ics-url.txt` | A private iCal address saved by an earlier build, if there is one (file mode 600). The app has no way to add one any more; if the file exists, Calendar Desk can still read it |
| `calendar-gate.json` | Only while Calendar Desk opens pages in the Calendar Desk window: the time the app was last started and a short **hash** (sha256) of each address just opened, never the address itself (file mode 600). It can stay on disk until the next page is opened or until Calendar Desk quits (it deletes the file at quit and at launch); it holds hashes only |
| `calendar-gate.lock` | An empty file (mode 600) that lets several clicks wait for each other. It is kept |
| `saved-meetings.json` | The last list of meetings Calendar Desk read (the next three days: title, time, call link, place, attached links, and which calendar and account each belongs to), kept so the menu and the reminders still work when the Mac is offline (file mode 600). Every good read replaces it; signing out of Google deletes it. No private calendar address, no cookies, no keys |
| `live-guard.json` | Live mode's pause: how many refusals in a row Google gave and until when live mode is paused. No addresses, no cookies |
| `manly-calendar.log` | Plain error details, no cookies or addresses |
| `Calendar Desk Setup.command` | The install script that **Install** runs (inside the welcome window; **Open in Terminal instead** opens it in Terminal) ([install.md](install.md#what-the-install-script-does)) |
| `first-run-done`, `install-requested`, `CalendarDesk-install.started`, `CalendarDesk-install.running`, `CalendarDesk-install.step`, `CalendarDesk-install.failed`, `live-updates` | Small marker files: the welcome window was shown, Install was pressed, the install script started or is running, which step it is on, why it stopped (one word), and whether Live updates is on (empty or one line, no addresses) |
| `.migrated-from-nextcal` | An empty marker (mode 600): the one-time copy of your settings from the early NextCal build ran. It copies only `ics-url.txt`, `web-api-key.txt`, `first-run-done` and the Live updates choice, and never changes the early folder |

Outside that folder Calendar Desk keeps a few settings in macOS's own preferences (the defaults system) for the app: the menu bar item's position, a note that the one-time copy from the early build ran, and the update checker's own settings (whether **Check for updates automatically** is on, when it last looked, and a version you chose to skip).

It also writes the following into the Calendar Desk window, because that is how it gives the Calendar Desk window its look: new-tab preferences in the Calendar Desk window's Firefox profile (its `user.js` file), the date icon in the Calendar Desk window's own bundle, and, in the same profile under `chrome/user`, a small script (`boot.sys.mjs`) with a picture (`dock-icon.icns`) and a style file (`userContent.css`, with one line in `user.js` that lets Firefox read it). Together they keep today's date on the Dock icon while the Calendar Desk window runs, put **Settings & More…** in its menus, hide the browser menus a calendar does not need and shorten the browser's own settings page. The script reads the picture and, when you choose **Settings & More…**, runs the macOS `open` command for Calendar Desk; it does nothing else (no network, no data). Two more files sit next to it: `offline.sys.mjs`, a small module that the script loads, and `offline.html`, a page. When Google Calendar cannot be loaded because there is no network (not for certificate errors, and not for any site but `calendar.google.com` and `accounts.google.com`), the module shows `offline.html` in that tab instead of the browser's error page. While that page is shown it checks `https://calendar.google.com` every 5 seconds, and again when the computer reports the network is back: a plain request for the site's icon, with no cookies, no data of yours and nothing else sent, and it opens your calendar again when the request works. Nothing leaves your computer except that request, and nothing of yours is kept. None of them holds any of your data; deleting the script, the module or the page is safe.

Calendar Desk keeps only the last list it read (the next three days' meetings) in a private file on your Mac, `saved-meetings.json`, so the menu and the reminders work when you are offline. Each good read replaces it, and signing out of Google removes it. It is never sent anywhere. (Early builds wrote a `cache.ics` copy of the private-address feed. Nothing used it, and the app deletes it at launch.)

macOS itself remembers whether **Open at login** is on (in Login Items). It is off unless you switch it on in Settings & More; Calendar Desk never switches it on by itself. The same page stores your **Live updates** choice in the settings folder. The Calendar app and its Firefox profile belong to Firefox PWA and are not part of Calendar Desk; they hold your Google sign-in for the Calendar Desk window.

## What Calendar Desk sends, and to whom

- **To Google (live mode)**: requests for your calendar list and your events, from your Mac, to calendar.google.com and to Google's web API host (clients6.google.com). They carry your Google cookies, a request signature built from one of them, the Calendar web app's public key, and a Firefox browser identification, as the calendar web page's own requests do. At most every 5 minutes. After three refusals in a row (HTTP 401, 403 or 429) live mode pauses for one hour. With **Live updates** switched off in Settings & More, live mode never calls Google; only an address saved by an earlier build is used, if there is one.
- **To Google (a saved private address)**: only if an earlier build saved such a file (see `ics-url.txt` above): a request for that address, nothing else.
- **To Manly Beach Labs, GitHub or X**: nothing by itself. Calendar Desk contains links (Settings & More page, the menu bar menu, welcome window). When you click one, your browser opens that page, and the page sees the tag in the link (below). Calendar Desk sends nothing in the background.
- **To Mozilla**: only if you click **Install**. Calendar Desk then downloads Mozilla's own Firefox from Mozilla's official link, `https://download.mozilla.org/?product=firefox-latest-ssl&os=osx` (it passes on to `download-installer.cdn.mozilla.net`), about 167 MB, and checks it against Mozilla's signature before use. The request carries no account and nothing about you beyond what any download sends (your address and the usual web request headers). Nothing is downloaded from GitHub or Homebrew during the install, and no Mac password is asked for. Calendar Desk never does this on its own. (A developer build without its own firefoxpwa still offers the older route: Apple's Command Line Tools installer and Homebrew, with a Mac password, which macOS asks for in its own window.)
- **To GitHub (the update check)**: once a day, and when you choose **Check for Updates…**, Calendar Desk downloads its update feed, `https://github.com/manlybeachlabs/calendar-desk/releases/download/channels/appcast.xml` (GitHub forwards it to its file server). The request is a plain HTTPS download with the user agent `CalendarDesk/<version>` (for example `CalendarDesk/0.2.1`); like any download it shows GitHub your IP address. Nothing else is sent: no system profile (Sparkle's optional profile is switched off), no identifier, no calendar data, no account. When a newer version is offered and you press **Install Update**, it downloads that version's disk image from the same GitHub release page. Switch **Check for updates automatically** off in Settings & More and nothing is sent until you choose **Check for Updates…** yourself. Without a network the daily check fails quietly and tries again the next day.
- **To Manly Beach Labs (a problem report or a message)**: only when you open **Report a Problem…** (from the menu, from an error, or from the question "Calendar Desk quit unexpectedly last time. Send a report?" at the next start) or **Send Feedback…** › **Send a message**, and then press **Send Report** (or **Send**). Nothing is collected or sent before that: the window first shows everything, and it says so at the top. A report holds: the Calendar Desk version and build; your system, its version and chip; whether Calendar Desk runs translated; the free disk space; where it happened (for example the setup step that failed); the problems Calendar Desk noticed, with your Yes, No or Not sure for each; your note and your email address if you typed them (both optional; the email address is used only to answer you); and the files listed under **Files we'll send**: `about.txt` (the same facts in words, and the versions of firefoxpwa and the Firefox engine), `setup.log` (each command of the last setup, its exit status and its last output lines) and `app.log` (the last 200 lines of Calendar Desk's log). Private details are removed from every file before you see it, and the row says how many: email addresses, your name, your account name and your computer's name, home folders and disk names, links (meeting links entirely, other links keep only the site and its path), cookies, tokens and keys, network addresses, and meeting titles. **View** shows a file exactly as it will be sent; untick a file to leave it out. A file over 256 KB loses its oldest lines first, and the row says so. For a message (**Send a message**), the log files start unticked. **Send** first asks the service for a small puzzle (`GET https://reports.manlybeachlabs.com/v1/challenge`), solves it on your computer (about half a second; it keeps the service free of spam), then posts the report to `https://reports.manlybeachlabs.com/v1/report`. The requests carry the user agent `CalendarDesk/<version> (<system>)` and, like any request, show your IP address to the service. The service removes private details again with the same rules. Reports are kept for 90 days and then deleted. To have yours deleted sooner, ask in a GitHub issue that names the report number the window showed ("Sent. Report number …"), or use the contact on the Manly Beach Labs support page that [SECURITY.md](../SECURITY.md) points to. Calendar Desk never sends a report by itself, and never in the background. To know whether it quit unexpectedly, Calendar Desk keeps one file, `running`, in its settings folder while it runs; it holds only the process number and the start time, never leaves your computer and is removed when you quit.
- **To GitHub (a problem report or feedback, by choice)**: only when you choose **Open GitHub Issue…** in the report window, or **Send Feedback…** › **Open a GitHub issue**. It opens a new issue page in your browser with a title and a few short facts in its address (the Calendar Desk version and your system; never the log lines and never your email address); from the report window it also puts the report text on your clipboard, which you paste yourself. **Copy** only puts the report text on your clipboard and sends nothing.
- **No analytics, no crash reports.**

## The `utm_` tag on links

Links to Manly Beach Labs, X and Calendar Desk's GitHub pages that the app opens, and links to Manly Beach Labs and X in this repo, end in a tag like:

```
https://manlybeachlabs.com/?utm_source=calendar-desk&utm_medium=app&utm_campaign=settings&utm_content=website
```

It only says that the click came from Calendar Desk, from which place (the Settings & More page, the menu bar menu, the welcome window, the README or the release notes) and which link it was. It carries nothing about you. The tag is added by one function in the code, and the full convention and every tagged link are listed in [marketing.md](marketing.md). You can delete the tag from the address before you press Enter.

## On Windows and Linux

This page describes the Mac app. The Windows and Linux apps (beta) follow the same rules: live mode reads the Calendar window's own sign-in the same way, events are kept only as that same last list, nothing is sent anywhere but Google, and there are no analytics. The differences:

| | Windows | Linux |
|---|---|---|
| Settings folder | `%APPDATA%\CalendarDesk` | `~/.config/calendar-desk` |
| What the welcome window downloads | firefoxpwa's installer from its GitHub release page (checked against a checksum), and Mozilla's Firefox engine (checked for Mozilla's signature) | firefoxpwa's package, found through GitHub's release list of the firefoxpwa project, and Mozilla's Firefox engine |
| Update check | none in the background: **Check for Updates…** opens the releases page | none in the background: **Check for Updates…** opens the releases page |

## How to check it yourself

1. **Read the code.** It is short and has one third-party dependency, [Sparkle](https://sparkle-project.org) (the updater many Mac apps use), for the update check. Its settings are the `SU…` keys of the app's `Info.plist`, written by `apps/macos/scripts/build-release.sh`. Calendar Desk's own network calls are `URLSession` and `URLRequest` uses:

   ```bash
   grep -rn "URLSession\|URLRequest" apps/macos/Sources/
   ```

2. **List every tagged link the app can open:**

   ```bash
   apps/macos/.build/release/CalendarDesk --brand-links     # after: (cd apps/macos && swift build -c release)
   ```

3. **Watch the connections of the running app** with any network monitor or firewall, or from Terminal:

   ```bash
   lsof -i -a -p "$(pgrep -x Calendar Desk)"
   ```

   You should see only Google hosts while it refreshes (in live mode: calendar.google.com and clients6.google.com), and GitHub once a day for the update check.

4. **Build it yourself** from the source and compare: see [For developers](../README.md#for-developers). Check a release download against its `.sha256` file: see [install.md](install.md#check-your-download-optional).

## Limits worth knowing

- Live mode is unofficial. It does not use Google's documented API route, uses the Calendar web app's own key and your own sign-in, and may conflict with Google's API terms. Google can change or block it at any time. You use it at your own risk.
- If an earlier build saved a private iCal address for you, anyone who has it can read your calendar. Treat it like a password, reset it in Google Calendar settings if it leaks, and delete `~/.config/manly-calendar/ics-url.txt` if you do not want Calendar Desk to use it. The file is readable only by you.
- Do not paste cookies, keys or private addresses into issues or screenshots.

Questions or a privacy concern: open an [issue](https://github.com/manlybeachlabs/calendar-desk/issues), or see [SECURITY.md](../SECURITY.md) for something sensitive.
