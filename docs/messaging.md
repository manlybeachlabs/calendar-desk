# Messaging

How we talk about Calendar Desk: who it is for, what we say to users, what we say to developers, and where each message is used. Positioning, voice, taglines and search phrases are in [marketing.md](marketing.md). Posts for each channel (drafts, not posted) are in [launch-drafts.md](launch-drafts.md).

Voice: relaxed, beach-side, warm. Short sentences, a little humour, never salesy. Benefit first, limit always. No hype words, no number we have not measured.

## Positioning

**Google Calendar on your desk.** Calendar Desk is a free, open source Mac app with two halves: your Google Calendar in its own window, with today's date on its Dock icon, and your next meeting in the menu bar, with a countdown and a one-click Join (plus the documents of the event). It needs no Google Cloud project and no extra account. It is an app from Manly Beach Labs: independent Mac apps, good software, better living.

**Status: early release.** Say so wherever the app is announced.

**Disclosure (use it, in one line, with every message that describes how Calendar Desk gets your calendar):** Live mode is unofficial: it uses Google's web endpoint with your own sign-in, may conflict with Google's API terms, may stop working at any time, and is used at your own risk. Calendar Desk is not affiliated with Google.

**Audience**

- *Primary:* people who live in Google Calendar on a Mac and join several calls a day (founders, managers, consultants, designers, engineers, remote workers). They want to see what is next at a glance.
- *Secondary:* developers who like small, readable native Mac apps and might contribute.
- *Not for:* people who need other calendars only (Outlook, iCloud) as a first-class feature, teams who need an admin console, anyone who needs an integration that Google itself supports.

**Tagline (primary):** Google Calendar on your desk. **Fallback:** Your next meeting, in your menu bar. Join in one click. (All eight options and the reasons: [marketing.md](marketing.md).)

## Copy blocks

**Headline:** Google Calendar on your desk.
**Sub-line:** Your Google Calendar in its own Mac window, with today's date on its Dock icon, and your next meeting in the menu bar with a one-click Join. Free and open source.

**30 words**

Calendar Desk puts Google Calendar on your desk: its own Mac window, with today's date on the Dock icon, and your next meeting in the menu bar with a one-click Join. Free and open source. Early release; live mode is unofficial.

**60 words**

Calendar Desk is a free Mac app for Google Calendar users. Your calendar has its own window, with today's date on its Dock icon. Your next meeting sits in the menu bar with the minutes left. One click on Join opens the call, and the documents of the meeting are one click away. No subscription, no extra account, and open source (MIT). Early release: live mode is unofficial and can stop working.

**120 words**

Calendar Desk is a small, free app for people who live in Google Calendar on a Mac. Your calendar has its own window and Dock icon, with today's date on it, and your next meeting sits in the menu bar with a countdown. When it has a call link, Join opens the call in one click. The documents and links of the meeting are listed under it. Meetings open in the Calendar Desk window, not a browser tab. When your day is done, a small beach umbrella (a moon at night) replaces the text. It is open source (MIT), with no subscription, no server of ours and no analytics. Tests run without a network. Early release, Mac only. Live mode uses Google's web endpoint, which is unofficial and may break.

**README hero** (the top of the README uses exactly this)

- Headline: Google Calendar on your desk.
- Sub-line: The full Google Calendar as a real Mac app: its own window, Dock icon and `⌘Tab`, with all your Google accounts. Your next meeting waits in the menu bar, with one-click Join and a reminder when the call starts.
- Then one bold line, Native and local: no Calendar Desk account, no Calendar Desk server, the calendar goes only between the Mac and Google under the person's own sign-in, only the last list read (the next three days' meetings) kept in a private file on the Mac so the menu and reminders work offline, removed when the person signs out (true to docs/privacy.md; "native" is the Swift app, the Calendar window is Google's web page in a Firefox engine, so never call the window native). Compare with other apps only in general words (no new account, no third-party server), never by name without a source.
- Then the Download button (it downloads this version's DMG directly), a small line with the version and a link to the release notes, the badges (version, macOS 13+, MIT, free), and the hero picture: the Calendar Desk window (`calendar-window.png`, still to be made) or, until it exists, the top of the menu (`hero-top.png`, cut from `hero.png`).
- Below, "What you get" as jobs, in this order: the full Google Calendar as a Mac app, all your Google accounts in one place, never miss a meeting (notice, menu bar signal, full-screen reminder), your day in the menu bar with one-click Join, a calm menu bar, private and free. The first two say what the app is; the menu bar and reminders say why it beats a browser tab.
- Benefit 1 (screenshot `hero.png`): **Always in view.** Your next meeting and the minutes left, in the menu bar. Join in one click.
- Benefit 2 (screenshot `menu-docs.png`): **Everything for the call.** The agenda, documents and links of a meeting are one click away.
- Benefit 3 (screenshot `idle-beach.png`): **Quiet when you are done.** No more meetings today? A little beach umbrella replaces the text (a moon at night).
- Then, in one line: early release, live mode is unofficial, with a link to "Read this first".

**Why you'll like it**

1. **Your next meeting is always in the menu bar.** Title and minutes left, so you stop checking the calendar tab.
2. **One-click Join.** Meet, Zoom, Teams, Webex, Whereby and GoTo links get their own button. ⌘J joins the running or next meeting.
3. **The documents and links of the meeting are one click away.** Attachments and links from the description are listed under the meeting.
4. **It opens in its own window, not a browser tab.** Google Calendar gets its own Calendar Desk window and a Dock icon with today's date (needs the free tools; without them, your default browser opens).
5. **Free and open source.** MIT licence, no subscription, no account of ours, no analytics in the app.
6. **A quiet end of day.** With nothing left today the menu bar shows a beach umbrella (a moon at night) instead of text.

**FAQ (short)**

- **Is it official?** No. Calendar Desk is an independent app from Manly Beach Labs and is not affiliated with Google. Live mode is unofficial.
- **How does it read my calendar?** Live mode uses the sign-in of the Calendar Desk window on your Mac and asks the web endpoint that calendar.google.com uses, from your Mac. There is no Calendar Desk server.
- **Is it free?** Yes: free, open source (MIT), no subscription. Live mode installs free tools; the install guide lists them.
- **What does it install?** The app is a drag-and-drop DMG. For live mode, a welcome window downloads one thing, Mozilla's Firefox (a minute or two, no administrator account, no Mac password), inside the same window, with a live console you can read, after you click. Firefox PWA is inside the app.
- **Does it work with other calendars?** No. It is built for Google Calendar.
- **What happens if Google changes something?** Live mode may stop working. The menu then says so, until an update. There is no auto-update: you download the new version.
- **How do I remove it?** By hand: quit with Quit Calendar Desk in the menu, drag Calendar Desk from Applications to the Trash and remove the Calendar Desk window app (`firefoxpwa site uninstall`). The install guide has every step and how to remove the tools too.

**What's coming** (plans, never promises; the list for users is [roadmap.md](roadmap.md)): profiles and AI agents with a `cdesk` command line tool, and a Homebrew cask. An extension mode that needs no private API requests is a plan we would like to look at if this early release works out; it is not started and has no date.

**Proof points (true today)**

- Free, MIT license, source on GitHub.
- Dock app with a window and a menu bar item, for macOS 13 or later, for Apple silicon and Intel Macs.
- Shows the next meeting with a countdown; `▸` while one is running.
- A separate Join button for Meet, Zoom, Teams, Webex, Whereby and GoTo links.
- Lists Drive attachments and links of each event (up to 3 under a row).
- Google Calendar as its own Mac app (using Firefox PWA, set up from the welcome window), with a date icon.
- The welcome window installs only what is missing, shows it as a row of tiles, and runs the install inside the same window, with a live console you can read.
- No Google Cloud project, no OAuth setup, no extra account.
- Runs on your Mac. No server of ours, no analytics in the app.
- Tests cover parsing, repeat rules, menu text and link extraction (golden files, no network).
- A **Live updates** switch in Settings & More turns live updates off (on by default); its help line says: "Your next meetings in the menu bar. Off: no meetings in the menu."
- Live mode asks Google at most every 5 minutes and pauses for an hour after three refusals in a row.
- Honest limit, always said: live mode uses Google's web endpoint, which is unofficial, may conflict with Google's API terms and can change. 

**What NOT to claim**

<!-- claims:off -->
- Notarized by Apple. Say it only when that release was checked and passed `spctl` and `stapler`.
- On the App Store, the Microsoft Store or a Linux app store (Snap Store, Flathub), or on phones and tablets.
- "Official", "approved", "safe with Google" or "compliant", or any link to Google that suggests approval. Live mode is the opposite: say it is unofficial.
- That it is a finished product. It is an early release.
- Number of users, downloads or stars, or any speed number we have not measured.
- "Never breaks", "100% private", "secure" without saying what is meant. Say what it does: it runs on your Mac and talks only to Google.
- Support for calendars other than Google Calendar as a feature.
- Auto-update (there is none).
- That the tools the welcome window installs are "popular", used by "millions", or all open source (Apple's tools are free, but we do not call them open source). Say only what the window says: free and well known. Do not use the real logos of those tools.
<!-- claims:on -->

Always include the limit: Google's web endpoint is unofficial and may change.

## Developer message

**Why open source.** A calendar app reads private data. You should be able to read the code, build it yourself and see that it talks only to Google. It is also a small, friendly Swift codebase with no dependencies, good for learning and for contributing.

**How it works, in five lines**

1. The app (Swift, AppKit) copies the cookie store of the Calendar Desk window, which is a Firefox PWA profile for calendar.google.com, and reads your Google cookies from the copy.
2. It signs requests the way the calendar web page does and calls the same web endpoint, with that page's own public key, read-only. Google expands repeating events. Gentle polling: at most every 5 minutes, a pause of an hour after three refusals.
3. If that is not set up or fails, the menu says so and tries again later. (The code can still read an iCal address saved earlier, with a built-in iCal and repeat-rule engine, but the app has no way to add one.)
4. The menu is built from upcoming events only. Join links and document links are extracted from attachments and descriptions.
5. Tests run on a sample calendar with a fake clock and time zone, so they need no network and no Google account.

**How to contribute.** Read [CONTRIBUTING.md](../CONTRIBUTING.md). Run `swift build -c release` in `apps/macos`, `apps/macos/Tests/run.sh` and `scripts/check-repo.sh`. Add a fixture event and a check line for any parsing or menu change. Never put real calendar data, cookies or secret addresses anywhere.

**Honest limits.** The Google web endpoint is unofficial, may conflict with Google's API terms and can change without notice. Live mode uses the Calendar web app's own key and a Firefox user agent; read the data flow in [how-it-works.md](how-it-works.md) before you build on it. The live Google calls and the windows are checked by hand. There is no auto-update yet. This is an early release.

**Roadmap (plans, never promises; the user-facing list is [roadmap.md](roadmap.md))**

Shipped in 0.2.0: reminders before a meeting and several calendars and Google accounts.

1. Profiles like Slack workspaces, and AI agents: agent-browser and a `cdesk` command line tool.
2. Planned: an extension mode that reads the calendar page you already have open, so no private API requests are needed (not started, no date).
3. A Homebrew cask and a choice of engine instead of Firefox PWA. (Notarized by Apple: 0.2.0 is, and its notes say so.)

## Release notes 0.2.0

Copy this into the GitHub release. Edit the signing line to match what really happened (see [releasing.md](releasing.md)).

```markdown
## Calendar Desk 0.2.0: the first public release (early release)

Google Calendar on your desk. Calendar Desk gives your Google Calendar its own Mac window, with today's date on the Dock icon, and shows your next meeting in the menu bar with a countdown and a one-click Join. Free and open source (MIT), for Mac.

**Read this first:** this is an early release. Live mode is unofficial: it uses Google's web endpoint with your own sign-in, may conflict with Google's API terms, may stop working at any time, and you use it at your own risk. Calendar Desk is not affiliated with Google.

**Install in 3 steps**
1. Download `CalendarDesk-0.2.0.dmg` below and open it.
2. Drag **Calendar Desk** onto **Applications**, then open it.
3. Follow the welcome window: it installs what live mode needs (inside the window, with a live console you can read) and asks you to sign in to Google Calendar.

**What is in it**
- The next meeting and the minutes left in the menu bar (`▸` while one is running).
- A Join button for every common call link: Meet, Zoom, Teams, Webex, Whereby, GoTo, Slack huddles, Jitsi, Chime, RingCentral, BlueJeans, Discord, Skype and FaceTime.
- A reminder before each meeting: a small notice in the corner 2 minutes before (or when it starts, 1, 5 or 10 minutes, or off), with Join and Dismiss; click a meeting in it for its details.
- A menu bar item that moves at minute 1 and when the meeting starts, until you click it.
- A full-screen reminder when the meeting starts, with Join, Snooze, Dismiss and Settings. On by default; switch it off in Settings & More.
- Several calendars and Google accounts: tick the calendars you want; meetings from every account sit in one list, marked with their account.
- The documents and links of each meeting, one click away.
- Google Calendar in a window of its own, with a date icon.
- A beach umbrella (a moon at night) when nothing is left today.
- One Settings & More page: Open at login (off until you switch it on), a Live updates switch, Set Up Calendar Desk, Reminders, Calendars and Accounts, and links to Manly Beach Labs, X and GitHub. Removing it is by hand, and the install guide shows how.
- Live mode asks Google at most every 5 minutes and pauses for an hour after three refusals in a row.

**What is unofficial, and known limits**
- Live mode is the unofficial part (see above). You can switch it off in Settings & More.
- It shows today and tomorrow, does not create or edit events. Reading a second Google account has not been tried against Google yet; if Google does not answer for it, Calendar Desk shows one account as before.
- Live mode needs Mozilla's Firefox, one free download of about 167 MB. The welcome window shows it before you click.
- Mac only, macOS 13 or later, Apple silicon and Intel. No auto-update: download the next version.
- Early release: rough edges are likely. Please tell us in an issue.

**Signing:** this build is signed with a Developer ID and notarized by Apple (checked with `spctl`: Notarized Developer ID), so macOS only asks the usual one-time question when you first open it. See the install guide: https://github.com/manlybeachlabs/calendar-desk/blob/main/docs/install.md

**Check your download:** the SHA-256 is in the attached `SHA256SUMS` file (`shasum -a 256 -c SHA256SUMS`).

**Thanks** to the Firefox PWA project, whose free and open source tool lets Google Calendar run as its own Mac app, and to Mozilla for Firefox. Bug reports, ideas and pull requests are welcome.

Calendar Desk is a free app from [Manly Beach Labs](https://manlybeachlabs.com/?utm_source=calendar-desk&utm_medium=release&utm_campaign=release_notes&utm_content=website). Follow [@manlybeachlabs](https://x.com/manlybeachlabs?utm_source=calendar-desk&utm_medium=release&utm_campaign=release_notes&utm_content=x).
```

Mark the GitHub release as a pre-release (`--prerelease`). Edit the signing line to match what really happened (see [releasing.md](releasing.md)); say "notarized" only if the build summary and `spctl` say so.

## Where each message is used

| Message | Used in |
|---|---|
| Headline, sub-line, three benefits | README top, GitHub repository social preview |
| 30-word version | README intro, X bio or pinned post, link previews |
| 60-word version | Product Hunt description, newsletter blurb |
| 120-word version | Release page, website entry for the app (if added), launch posts |
| Why you'll like it | README "What you get", release notes |
| FAQ | README FAQ, release page |
| Proof points | Review of claims before any post; README facts |
| Disclosure line | README "Read this first", privacy.md, install.md, how-it-works.md, release notes, every post that explains how it works |
| What not to claim | Checklist for every text before it goes out |
| Developer message | README "For developers", CONTRIBUTING, how-it-works, posts for developer audiences |
| Release notes 0.2.0 | GitHub release, CHANGELOG (short form) |
| Posts for X, LinkedIn, Hacker News, Product Hunt, Reddit, newsletter | [launch-drafts.md](launch-drafts.md), after the maker says go |
