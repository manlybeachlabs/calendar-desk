# Calendar Desk: questions, settings and limits

The [README](../README.md) is the short tour. This page has the answers, the settings and the limits. Installing step by step: [install.md](install.md). Something broken: [troubleshooting.md](troubleshooting.md).

## FAQ

**Is Calendar Desk really free?** Yes: free and open source under the MIT license. No subscription, no paid tier, no account.

**Is it from Google?** No. It is an independent project, not affiliated with Google. Live mode is unofficial (see [Read this first](../README.md#read-this-first)).

**Is it the whole Google Calendar?** Yes. The Calendar Desk window opens calendar.google.com itself, so everything Google Calendar does on the web works there: week and month views, creating and editing events, invitations, search. Calendar Desk adds the Mac parts around it: its own window, tabs and menus, a Dock icon with today's date, the menu bar item and the reminders.

**Do I need a Google Cloud project or an API key?** No. You sign in to Google in the Calendar Desk window, as in a browser, and that is all.

**Can I use several Google accounts?** Yes: **Add Google Account…** in Settings & More, under Calendars and Accounts, opens Google's sign-in in the Calendar Desk window, and the meetings of every account show in one list, each marked with its account. Reading a second account has not been tried against Google yet (see [Limits](#limits-you-should-know)).

**Will it remind me before a meeting?** Yes. A notice 2 minutes before by default (or when it starts, 1, 5 or 10 minutes, or off), a menu bar item that glows 1 minute before and turns red at the start until you click it, and a full-screen reminder at the start (on by default; you can switch it off in Settings & More, under Reminders). While your microphone is in use, the full-screen reminder gives way to the notice.

**What does it download?** One thing: Mozilla's own Firefox (about 167 MB), straight from Mozilla, when you click **Install** in the welcome window. Live mode runs Google Calendar as its own Mac app, and that needs a real browser engine. The helper that does it, firefoxpwa, is already inside Calendar Desk, so there is no Homebrew, no Apple Developer Tools, no administrator account and no Mac password. The download is checked against Mozilla's signature before it is used. The script it runs is in [install.md](install.md#what-the-install-script-does).

**How long does the install take, and how much space does it use?** A minute or two. It adds about 570 MB on your disk (the profile grows after you sign in); the app itself is about 26 MB.

**Why Firefox PWA and not Chrome?** Calendar Desk needs a real browser engine (so Google sign-in just works) that it can turn into its own Mac app, with its own Dock icon, menus and profile. Firefox PWA does that, and it is free and open source.

**Does it work with Google Workspace accounts?** It works with the account you sign in with. If your organisation blocks sign-in in Firefox, live mode is blocked too.

**Does it work with other calendars?** No. It is built for Google Calendar.

**Is there a Windows or Linux version?** No. Calendar Desk is a Mac app. <!-- claim-ok -->

**How do I update?** From 0.2.1 on, Calendar Desk looks for a new version once a day and asks you before it installs it (**Check for Updates…** in the menu looks at once; you can switch the daily check off in Settings & More). From 0.2.0, download the new DMG from the [releases page](https://github.com/manlybeachlabs/calendar-desk/releases) and drag Calendar Desk onto Applications again. Your settings stay, and so do your Google sign-in and Firefox profile; nothing of Homebrew's is removed ([Updating from 0.2.0](install.md#updating-from-020)). [More](install.md#update). On Windows and Linux Calendar Desk does not update itself: **Check for Updates…** shows the version you have and opens the releases page; download the newer .msi, .deb or .rpm and install it over the old one, and your settings stay.

**What happens if Google changes something?** Live mode may stop working. Calendar Desk then shows a warning until it is updated.

**How do I remove it?** Switch **Open at login** off, choose **Quit Calendar Desk** in the menu, drag Calendar Desk from Applications to the Trash, and remove the Calendar Desk window app. Every step, and the folders to delete: [install.md](install.md#uninstall).

**Something does not work.** Start with [troubleshooting.md](troubleshooting.md), then open an [issue](https://github.com/manlybeachlabs/calendar-desk/issues/new/choose). Never paste cookies or keys into an issue, and change names and titles in screenshots first.

## Settings & More

One page, from the menu (`⌘,`) or the Calendar Desk window's app menu:

<img src="images/settings.png" width="460" alt="The Settings & More page: Open at login and Live updates, Set Up Calendar Desk, the Reminders section and Calendars and Accounts with two made-up accounts">

- **Open at login** (off by default) and **Live updates** (on by default; off: no meetings in the menu).
- **Check for updates automatically** (on by default). At the top, next to the version, **Check for Updates…** (it is also right under the About item in the Calendar window's app menu).
- **Set Up Calendar Desk…** opens the welcome window again.
- Reminders: when to remind (2 minutes before by default; 0, 1, 5 or 10 minutes, or off), the menu bar signal, the full-screen reminder (on by default, with its microphone rule) and a sound.
- Calendars and Accounts: a tick for each calendar (ticked calendars show in the menu bar and remind), and **Add Google Account…**.
- The version with a What's new link, and links to Manly Beach Labs.

More about the page: [how-it-works.md](how-it-works.md#the-settings--more-page).

## How it works, in plain words

1. Calendar Desk turns calendar.google.com into its own Mac app (with the free [Firefox PWA](https://pwasforfirefox.filips.si/) tool, which is inside Calendar Desk), and you sign in to Google there, like in any browser.
2. Every few minutes, the menu bar part reads your next meetings with that same sign-in, from your Mac, straight from Google.
3. It finds the call link and the documents of each meeting, builds the menu and plans the reminders. Nothing leaves your Mac except the requests to Google.

The full data flow, for the curious: [how-it-works.md](how-it-works.md). Everything that is read, stored and sent: [privacy.md](privacy.md).

## Limits you should know

- **Live mode is unofficial** (see [Read this first](../README.md#read-this-first)). That is why you need no Google Cloud project, and also why Google can break it without notice. When that happens Calendar Desk shows a warning until it is updated.
- It reads the Google accounts signed in to the Calendar Desk window. The first time, the calendars you switched off in Google Calendar (and holidays and birthdays) start unticked; you choose in Settings & More. Reading a second account has not been tried against Google yet: if Google does not answer for it, Calendar Desk shows one account as before.
- The menu shows today and tomorrow. Events you declined and cancelled events are hidden.
- Reminders are Calendar Desk's own windows, so they also show during Focus and Do Not Disturb. They need Calendar Desk running.
- Live mode asks Google at most every 5 minutes, and never with **Live updates** off. After three refusals in a row it pauses for an hour, and says so in the menu.
- Live mode needs Mozilla's Firefox, which the welcome window downloads (about 167 MB, about 570 MB on disk): [install.md](install.md#requirements-and-how-to-remove-them). A standard (non-administrator) account can install it.
- macOS hides menu bar items that do not fit. If Calendar Desk disappears behind the « chevron, close another menu bar item. More in [troubleshooting.md](troubleshooting.md).

## Credits

- [Firefox PWA](https://pwasforfirefox.filips.si/), the free and open source tool that lets Google Calendar run as its own Mac app.
- Mozilla's Firefox, the engine underneath, which each person downloads from Mozilla.
- [Homebrew](https://brew.sh): 0.2.0 used it to install Firefox PWA, and a developer build still can.
- Code that follows other open source projects, with its license: [THIRD-PARTY-NOTICES.md](../THIRD-PARTY-NOTICES.md).
