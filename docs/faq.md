# Calendar Desk: questions, settings and limits

The [README](../README.md) is the short tour. This page has the answers, the settings and the limits. Installing step by step: [install.md](install.md). Something broken: [troubleshooting.md](troubleshooting.md).

## FAQ

**Is Calendar Desk really free?** Yes: free and open source under the MIT license. No subscription, no paid tier, no account.

**Is it from Google?** No. It is an independent project, not affiliated with Google. Live mode is unofficial (see [Read this first](../README.md#read-this-first)).

**Is it the whole Google Calendar?** Yes. The Calendar Desk window opens calendar.google.com itself, so everything Google Calendar does on the web works there: week and month views, creating and editing events, invitations, search. Calendar Desk adds the Mac parts around it: its own window, tabs and menus, a Dock icon with today's date, the menu bar item and the reminders.

**Do I need a Google Cloud project or an API key?** No. You sign in to Google in the Calendar Desk window, as in a browser, and that is all.

**Can I use several Google accounts?** Yes: **Add Google Account…** in Settings & More, under Calendars and Accounts, opens Google's sign-in in the Calendar Desk window, and the meetings of every account show in one list, each marked with its account. Reading a second account has not been tried against Google yet (see [Limits](#limits-you-should-know)).

**Will it remind me before a meeting?** Yes. A notice 2 minutes before by default (or when it starts, 1, 5 or 10 minutes, or off), a menu bar item that glows 1 minute before and turns red at the start until you click it, and a full-screen reminder at the start (on by default; you can switch it off in Settings & More, under Reminders). While your microphone is in use, the full-screen reminder gives way to the notice.

**Why does it install Homebrew and other tools?** Live mode runs Google Calendar as its own Mac app, which needs Firefox PWA, a free open source tool, and Homebrew is the standard way to install it. The welcome window lists exactly what it will install before you click, and the script it runs is in [install.md](install.md#what-the-install-script-does).

**Why Firefox PWA and not Chrome?** Calendar Desk needs a real browser engine (so Google sign-in just works) that it can turn into its own Mac app, with its own Dock icon, menus and profile. Firefox PWA does that, and it is free and open source.

**Does it work with Google Workspace accounts?** It works with the account you sign in with. If your organisation blocks sign-in in Firefox, live mode is blocked too.

**Does it work with other calendars?** No. It is built for Google Calendar.

**Is there a Windows or Linux version?** No. Calendar Desk is a Mac app. <!-- claim-ok -->

**How do I update?** From 0.2.1 on, Calendar Desk looks for a new version once a day and asks you before it installs it (**Check for Updates…** in the menu looks at once; you can switch the daily check off in Settings & More). From 0.2.0, download the new DMG from the [releases page](https://github.com/manlybeachlabs/calendar-desk/releases) and drag Calendar Desk onto Applications again. Your settings stay. [More](install.md#update).

**What happens if Google changes something?** Live mode may stop working. Calendar Desk then shows a warning until it is updated.

**How do I remove it?** Switch **Open at login** off, choose **Quit Calendar Desk** in the menu, drag Calendar Desk from Applications to the Trash, and remove the Calendar Desk window app with `firefoxpwa site uninstall`. Every step, and how to remove the tools too: [install.md](install.md#uninstall).

**Something does not work.** Start with [troubleshooting.md](troubleshooting.md), then open an [issue](https://github.com/manlybeachlabs/calendar-desk/issues/new/choose). Never paste cookies or keys into an issue, and change names and titles in screenshots first.

## Settings & More

One page, from the menu (`⌘,`) or the Calendar Desk window's app menu:

<img src="images/settings.png" width="460" alt="The Settings & More page: Open at login and Live updates, Set Up Calendar Desk, the Reminders section and Calendars and Accounts with two made-up accounts">

- **Open at login** (off by default) and **Live updates** (on by default; off: no meetings in the menu).
- **Check for updates automatically** (on by default) and **Check for Updates…**.
- **Set Up Calendar Desk…** opens the welcome window again.
- Reminders: when to remind (2 minutes before by default; 0, 1, 5 or 10 minutes, or off), the menu bar signal, the full-screen reminder (on by default, with its microphone rule) and a sound.
- Calendars and Accounts: a tick for each calendar (ticked calendars show in the menu bar and remind), and **Add Google Account…**.
- The version with a What's new link, and links to Manly Beach Labs.

More about the page: [how-it-works.md](how-it-works.md#the-settings--more-page).

## How it works, in plain words

1. Calendar Desk turns calendar.google.com into its own Mac app (with the free [Firefox PWA](https://pwasforfirefox.filips.si/) tool), and you sign in to Google there, like in any browser.
2. Every few minutes, the menu bar part reads your next meetings with that same sign-in, from your Mac, straight from Google.
3. It finds the call link and the documents of each meeting, builds the menu and plans the reminders. Nothing leaves your Mac except the requests to Google.

The full data flow, for the curious: [how-it-works.md](how-it-works.md). Everything that is read, stored and sent: [privacy.md](privacy.md).

## Limits you should know

- **Live mode is unofficial** (see [Read this first](../README.md#read-this-first)). That is why you need no Google Cloud project, and also why Google can break it without notice. When that happens Calendar Desk shows a warning until it is updated.
- It reads the Google accounts signed in to the Calendar Desk window. The first time, the calendars you switched off in Google Calendar (and holidays and birthdays) start unticked; you choose in Settings & More. Reading a second account has not been tried against Google yet: if Google does not answer for it, Calendar Desk shows one account as before.
- The menu shows today and tomorrow. Events you declined and cancelled events are hidden.
- Reminders are Calendar Desk's own windows, so they also show during Focus and Do Not Disturb. They need Calendar Desk running.
- Live mode asks Google at most every 5 minutes, and never with **Live updates** off. After three refusals in a row it pauses for an hour, and says so in the menu.
- Live mode needs four free tools (Apple's developer tools, Homebrew, Firefox PWA and the Firefox engine); the welcome window installs the missing ones. About 1 GB for Apple's tools and about 530 MB for the Firefox engine, plus Homebrew if you don't have it: [install.md](install.md#requirements-and-how-to-remove-them).
- You need an administrator account to install it the first time; a standard user has to ask an administrator.
- macOS hides menu bar items that do not fit. If Calendar Desk disappears behind the « chevron, close another menu bar item. More in [troubleshooting.md](troubleshooting.md).

## Credits

- [Firefox PWA](https://pwasforfirefox.filips.si/), the free and open source tool that lets Google Calendar run as its own Mac app.
- [Homebrew](https://brew.sh), which installs it, and Mozilla's Firefox engine underneath.
- Code that follows other open source projects, with its license: [THIRD-PARTY-NOTICES.md](../THIRD-PARTY-NOTICES.md).
