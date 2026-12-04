<!-- For editors: this page is the short tour. One line and one picture per feature; every detail lives in docs/ (faq.md, install.md,
     privacy.md, how-it-works.md) or CONTRIBUTING.md. Pictures: apps/macos/scripts/make-screenshots.sh (made-up meetings only).
     Wording rules: docs/messaging.md. scripts/check-repo.sh checks claims, links, pictures and the Download links (they name
     the version in VERSION). -->

<p align="center">
  <img src="apps/macos/assets/AppIcon.svg" width="88" height="88" alt="The Calendar Desk icon: a purple calendar with a lightning mark">
</p>

<div align="center">

# Calendar Desk

### Google Calendar on your desk.

The full Google Calendar as a real desktop app for **Mac, Windows and Linux**: its own window, Dock icon and `⌘Tab` on a Mac, its own taskbar button on Windows and Linux, with several Google accounts. Your next meeting waits in the menu bar or the tray, with one-click Join and a reminder when the call starts.

**🔒 Native and local.** A native app with no account and no server of its own: your calendar goes only between your computer and Google, under your own Google sign-in, and we never see it. Calendar Desk keeps only the last list it read (the next three days' meetings) in a private file on your computer, so the menu and reminders work offline, and signing out removes it; the Calendar window is Google's own web page.

</div>

<p align="center">
  <a href="https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.1/CalendarDesk-0.3.1.dmg"><img src="https://img.shields.io/badge/Download_for_Mac-free-6450D5?style=for-the-badge&logo=apple&logoColor=white" alt="Download Calendar Desk for Mac (free)" height="44"></a>
  <a href="https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.1/CalendarDesk-0.3.1-windows-x64.msi"><img src="https://img.shields.io/badge/Download_for_Windows-free-6450D5?style=for-the-badge&logo=windows&logoColor=white" alt="Download Calendar Desk for Windows (free)" height="44"></a>
  <a href="#download"><img src="https://img.shields.io/badge/Download_for_Linux-free-6450D5?style=for-the-badge&logo=linux&logoColor=white" alt="Download Calendar Desk for Linux (free)" height="44"></a>
  <br>
  <sub>macOS 13+, Apple silicon and Intel · Windows 10 and 11 x64, Windows 11 ARM64 · Ubuntu 24.04+, Fedora 40+ and other Linux, x86_64 and aarch64 · <a href="https://github.com/manlybeachlabs/calendar-desk/releases/tag/v0.3.1">Release notes and checksums</a></sub>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/version-0.3.1-6450D5" alt="Version 0.3.1">
  <img src="https://img.shields.io/badge/macOS-13%2B-blue" alt="macOS 13 or later">
  <img src="https://img.shields.io/badge/Windows-10%20%7C%2011-blue" alt="Windows 10 or 11">
  <img src="https://img.shields.io/badge/Linux-Ubuntu%20%7C%20Fedora-blue" alt="Linux: Ubuntu or Fedora">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license"></a>
  <img src="https://img.shields.io/badge/price-free-brightgreen" alt="Free">
</p>

<!-- Hero picture: the Calendar Desk window. Made with a spare Google account and made-up meetings; its avatar and calendar name are
     replaced by CSS in a throw-away profile (how: docs/marketing.md, "The Calendar window picture"). Never a real account. -->
<p align="center">
  <img src="docs/images/calendar-window.png" width="760" alt="The Calendar Desk window: Google Calendar's week view with made-up meetings (Team standup, Design review, Customer call, Q1 roadmap planning), in its own Mac window with tabs">
  <br>
  <sub>Google Calendar in the Calendar Desk window, with made-up meetings.</sub>
</p>

## What you get

**🗓 The full Google Calendar, as a desktop app.** It is calendar.google.com itself, in its own window with its own tabs and menus, with today's date on its Dock icon (on Windows and Linux, its taskbar icon). Everything Google Calendar does works here; you just stop losing it among your browser tabs.

**🔑 Sign in with a passkey.** When Google asks for your passkey, your system shows its own passkey window: on a Mac Touch ID, iCloud Keychain or your phone, like in Safari; on Windows, Windows Hello.

**🔄 Always up to date.** On a Mac, Calendar Desk looks for a new version once a day and installs it only when you say so (**Check for Updates…** in the menu looks at once). On Windows and Linux, Calendar Desk does not update itself yet: **Check for Updates…** shows the version you have and opens the releases page, and you install the newer file over the old one (your settings stay).

**👥 All your Google accounts in one place.** Every meeting from every account in one list, each marked with its account. Tick the calendars that should show and remind. (Early release: reading a second account has not been tried against Google yet.)

<img src="docs/images/accounts.png" width="460" alt="Settings & More, Calendars and Accounts: two made-up Google accounts, work@example.com with its Work calendar and me@example.com with its Personal calendar, each with a tick, and the Add Google Account button">

**🔔 Never miss a meeting.** A small notice 2 minutes before, a menu bar item that glows at 1 minute and turns red at the start, and a full-screen reminder when the call begins. The notice and the full-screen reminder each have a Join button.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/notice-dark.png">
  <img src="docs/images/notice-light.png" width="388" alt="The reminder notice in the corner: Design review, in 2 min, with a Join button for Google Meet and Dismiss">
</picture>

<img src="docs/images/menubar-signal.png" width="720" alt="The Calendar Desk menu bar item three times: still 2 minutes before, glowing 1 minute before, red when the meeting starts">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/fullscreen-dark.png">
  <img src="docs/images/fullscreen-light.png" width="560" alt="The full-screen reminder at the start of a meeting: Starting now, Design review, a large Join Google Meet button, Dismiss and Snooze 1 minute, over a blurred desktop">
</picture>

**⏱ Your day in the menu bar or tray, Join in one click.** Your next meeting and the minutes left, always in view. Meet, Zoom, Teams and other call links get a Join button, and the meeting's documents are right under it.

<p><a href="docs/images/hero.png"><img src="docs/images/hero-top.png" width="414" alt="Calendar Desk in the menu bar: the next meeting with its countdown, and the open menu with today's meetings, Join buttons and the documents of a meeting"></a></p>

**🏖 A calm menu bar when the day is done.** No more meetings today? A little beach umbrella, or a moon at night.

<img src="docs/images/idle-beach.png" width="160" alt="The idle menu bar icon by day: a beach umbrella"> <img src="docs/images/idle-moon.png" width="160" alt="The idle menu bar icon by night: a moon with stars">

The pictures show the Mac app. On Windows and Linux the same menu and reminders live in the tray, in each system's own style ([Windows](docs/install-windows.md), [Linux](docs/install-linux.md#reminders)).

**💸 Free and open source.** No subscription, no analytics, MIT license. Everything it reads, keeps and sends: [privacy](docs/privacy.md).

## Read this first

Calendar Desk is an **early release**, not affiliated with Google. Its live mode (on by default: how the app reads your calendar) is **unofficial**: it reads your calendar the way calendar.google.com does, with your own sign-in, which may conflict with Google's API terms and may stop working if Google changes something. You can switch it off any time (**Live updates** in Settings & More). The details: [how it works](docs/how-it-works.md) and [limits](docs/faq.md#limits-you-should-know).

## Download

Pick your system, then your processor. Not sure which processor? Windows: **Settings > System > About**, "System type". Linux: run `uname -m` (`x86_64` or `aarch64`). Every Mac uses the same file.

| Your computer | Processor | Download | Then |
|---|---|---|---|
| **Mac**, macOS 13 (Ventura) or later | Apple silicon or Intel | [CalendarDesk-0.3.1.dmg](https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.1/CalendarDesk-0.3.1.dmg) | Drag it onto Applications and open it. [Mac guide](docs/install-macos.md) |
| **Windows** 10 or 11 | x64 (Intel, AMD) | [CalendarDesk-0.3.1-windows-x64.msi](https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.1/CalendarDesk-0.3.1-windows-x64.msi) | Double-click it. [Windows guide](docs/install-windows.md) |
| **Windows** 11 | ARM64 (Snapdragon) | [CalendarDesk-0.3.1-windows-arm64.msi](https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.1/CalendarDesk-0.3.1-windows-arm64.msi) | Double-click it. [Windows guide](docs/install-windows.md#which-file) |
| **Ubuntu** 24.04+, **Debian** 13, **Linux Mint** 22 | x86_64 (Intel, AMD) | [CalendarDesk-0.3.1-linux-x86_64.deb](https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.1/CalendarDesk-0.3.1-linux-x86_64.deb) | `sudo apt install ./CalendarDesk-0.3.1-linux-x86_64.deb`. [Linux guide](docs/install-linux.md) |
| **Ubuntu** 24.04+, **Debian** 13 | aarch64 (ARM) | [CalendarDesk-0.3.1-linux-aarch64.deb](https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.1/CalendarDesk-0.3.1-linux-aarch64.deb) | `sudo apt install ./<file>`. [Linux guide](docs/install-linux.md#which-file) |
| **Fedora** 41, 42, **openSUSE** Tumbleweed | x86_64 (Intel, AMD) | [CalendarDesk-0.3.1-linux-x86_64.rpm](https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.1/CalendarDesk-0.3.1-linux-x86_64.rpm) | `sudo dnf install ./CalendarDesk-0.3.1-linux-x86_64.rpm`. [Linux guide](docs/install-linux.md) |
| **Fedora** 41, 42, **openSUSE** Tumbleweed | aarch64 (ARM) | [CalendarDesk-0.3.1-linux-aarch64.rpm](https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.1/CalendarDesk-0.3.1-linux-aarch64.rpm) | `sudo dnf install ./<file>`. [Linux guide](docs/install-linux.md#which-file) |
| **Other Linux** (Arch, Manjaro, others with GTK 4) | x86_64 (Intel, AMD) | [CalendarDesk-0.3.1-linux-x86_64.tar.gz](https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.1/CalendarDesk-0.3.1-linux-x86_64.tar.gz) | Unpack it, run `./install.sh`. [Linux guide](docs/install-linux.md#other-linux-systems-the-targz) |
| **Other Linux** (Arch, Manjaro, others with GTK 4) | aarch64 (ARM) | [CalendarDesk-0.3.1-linux-aarch64.tar.gz](https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.1/CalendarDesk-0.3.1-linux-aarch64.tar.gz) | Unpack it, run `./install.sh`. [Linux guide](docs/install-linux.md#other-linux-systems-the-targz) |

Install takes about a minute: a welcome window downloads what live mode needs, Mozilla's Firefox engine, and helps you sign in to Google.

- **Mac:** signed and notarized by Apple, so macOS only asks the usual one-time question about an app downloaded from the internet. From then on Calendar Desk updates itself, after asking you. (If macOS ever blocks an older, unsigned build: **Open Anyway** in System Settings > Privacy & Security, then enter your Mac password.)
- **Windows (beta):** the installer is not signed yet, so Windows SmartScreen warns you the first time: click **More info**, then **Run anyway** ([why and how](docs/install-windows.md#first-time-you-open-it-the-smartscreen-warning)). Usually no administrator account needed.
- **Linux (beta):** GNOME needs the AppIndicator extension to show the tray icon ([how](docs/install-linux.md#the-tray)).

Checksums for every file: `SHA256SUMS` on the [release page](https://github.com/manlybeachlabs/calendar-desk/releases/tag/v0.3.1).

## What's next

**Coming** (plans, not promises): profiles like Slack workspaces; an AI agent such as Claude working with your calendar through a small `cdesk` command; an extension mode that reads the calendar page you already have open (not started, no date). [Roadmap](docs/roadmap.md) · [What changed](CHANGELOG.md)

## More

[FAQ, settings and limits](docs/faq.md) · Install guides for [Mac](docs/install-macos.md), [Windows](docs/install-windows.md) and [Linux](docs/install-linux.md) · [Privacy](docs/privacy.md) · [Troubleshooting](docs/troubleshooting.md) · [Report a problem](https://github.com/manlybeachlabs/calendar-desk/issues/new/choose)

## For developers

One repo for all three systems: the Mac app is a Swift package (`apps/macos`, one dependency, [Sparkle](https://sparkle-project.org) for updates); the Windows and Linux apps (`apps/windows`, `apps/linux`) share a C# core (`core`); every platform's tests read the same expected results (`shared/tests`). No network and no Google account needed for the tests. Start with [CONTRIBUTING.md](CONTRIBUTING.md), [the repository layout](docs/repository.md) and [how it works](docs/how-it-works.md).

## Made by Manly Beach Labs

Calendar Desk is a free app from [Manly Beach Labs](https://manlybeachlabs.com/?utm_source=calendar-desk&utm_medium=github&utm_campaign=readme&utm_content=website): independent apps. Good software. Better living. Follow [@manlybeachlabs on X](https://x.com/manlybeachlabs?utm_source=calendar-desk&utm_medium=github&utm_campaign=readme&utm_content=x).

[MIT license](LICENSE). Built on [Firefox PWA](https://pwasforfirefox.filips.si/), which is inside the app, and Mozilla's Firefox ([credits](docs/faq.md#credits)). Calendar Desk is an independent project, not affiliated with, endorsed by or sponsored by Google LLC. Google Calendar, Google Meet, Google Docs and Google Drive are trademarks of Google LLC.
