# Install Calendar Desk on Windows

On a Mac or Linux? See [Install on a Mac](install-macos.md) or [Install on Linux](install-linux.md).

Calendar Desk for Windows is a normal Windows app. You download one file, double-click it and open the app. You do not need an administrator account, Python, Visual Studio or a copy of this repo. The one thing it needs besides itself is Mozilla's Firefox engine: the welcome window downloads it for you when you click **Install**.

This is a **beta**. The Windows installer is not signed yet, so Windows shows a warning the first time (see [First time you open it](#first-time-you-open-it-the-smartscreen-warning)). Live mode is unofficial, as on the Mac: it uses Google's web endpoint with your own sign-in, may conflict with Google's API terms and may stop working at any time. **Live updates** in Settings & More switches it off. Details: [README](../README.md#read-this-first).

## Which file

Most PCs (Intel or AMD) need the **x64** file. PCs with a Snapdragon or other ARM chip (for example a Surface Pro with Snapdragon, or a Copilot+ PC with Snapdragon X) need the **ARM64** file. Not sure? Open **Settings > System > About** and look at **System type**: "x64-based processor" means x64, "ARM-based processor" means ARM64.

| Windows | x64 (Intel, AMD) | ARM64 (Snapdragon and other ARM chips) |
| --- | --- | --- |
| Windows 11 (23H2, 24H2, 25H2) | [CalendarDesk-0.3.1-windows-x64.msi](https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.1/CalendarDesk-0.3.1-windows-x64.msi). Tested here. | [CalendarDesk-0.3.1-windows-arm64.msi](https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.1/CalendarDesk-0.3.1-windows-arm64.msi). Built and checked, not yet tried on an ARM PC. |
| Windows 10 (22H2) | The same x64 file. | The ARM64 file installs, and the tray and reminders should work (not tried yet), but the Calendar window cannot open: its helper, Firefox PWA, exists for Windows only as an x64 program, and Windows 10 on ARM cannot run x64 programs. Windows 11 on ARM can. |
| 32-bit Windows, Windows 8.1 or older | Not supported. | Not supported. |

Each file is about 50 to 55 MB: it carries everything it needs, so there is no separate .NET to install. Other versions and the checksums (`SHA256SUMS`) are on the [releases page](https://github.com/manlybeachlabs/calendar-desk/releases).

## Install

1. Download the file for your PC from the table above.
2. Double-click the downloaded file. If Windows shows the SmartScreen warning, follow [the steps below](#first-time-you-open-it-the-smartscreen-warning).
3. The installer runs for a few seconds, with no administrator prompt, and Calendar Desk opens by itself. It installs for your account only, in `%LOCALAPPDATA%\Programs\Calendar Desk`, and adds a **Calendar Desk** folder to the Start menu.
4. A welcome window opens. Click **Install**: it downloads the Firefox engine from Mozilla (a minute or two), then shows the sign-in step.

## First time you open it (the SmartScreen warning)

Because the installer is not signed yet, Windows SmartScreen does not know it. It does not mean the file is damaged. You see a blue window:

> **Windows protected your PC**
> Microsoft Defender SmartScreen prevented an unrecognized app from starting. Running this app might put your PC at risk.

1. Click **More info**. The window now shows the file name, "Publisher: Unknown publisher" and a second button.
2. Click **Run anyway**.

Windows asks this once per downloaded file. Some browsers also say the download "isn't commonly downloaded": choose **Keep** (in Edge, the **...** menu next to the download, then **Keep**, then **Keep anyway**). To check the file against the release's `SHA256SUMS`, in PowerShell: `Get-FileHash .\CalendarDesk-0.3.1-windows-x64.msi`. On Windows 11 with Smart App Control switched on, Windows may block an unsigned installer without a **Run anyway** button; then Calendar Desk cannot be installed until the installer is signed.

## The welcome window

One window, one button. **Install** downloads firefoxpwa (the small tool that runs Google Calendar as its own window, about 10 MB, checked against a checksum) and Mozilla's Firefox engine (checked for Mozilla's signature), then the window moves to the sign-in step. Windows may ask for permission once if firefoxpwa cannot be installed for your account only. Nothing else on your PC is changed.

Click **Sign In to Google** to open the Calendar window on Google's sign-in page. Sign in there, with a password or a passkey through Windows Hello. Calendar Desk never sees your password.

## Using Calendar Desk on Windows

- **Tray:** your next meeting sits in the notification area at the right of the taskbar (click the arrow if the icon is hidden, and drag it onto the taskbar to keep it visible). Click it for today and tomorrow, **Join** for every call, the meeting's documents, **Refresh Now**, **Open Calendar Desk**, **Check for Updates…**, **Settings & More…** and **Quit Calendar Desk**.
- **Calendar window:** Google Calendar as its own app, named **Calendar Desk**, with its own taskbar button. The button and the Start menu entry show today's weekday and day; the picture changes at midnight and when the PC wakes up, light or dark like your taskbar.
- **Reminders:** a small notice before the meeting with **Join**, the tray icon signals at 1 minute and at the start, and a full-screen reminder with **Join**, **Snooze** and **Dismiss** when the call begins.
- **Start at login:** off until you switch on **Open at login** in **Settings & More…**.

## Update

Calendar Desk does not update itself on Windows. **Check for Updates…** in the tray menu shows the version you have and has **Open Releases Page**. Download the newer .msi for your PC there and open it: it installs over the old version, and your settings stay.

## Remove it

**Settings > Apps > Installed apps > Calendar Desk > Uninstall**, or right-click the .msi and choose **Uninstall**.
This removes the app, its Start menu folder, the Calendar window and its sign-in, its settings and the "Open at login" entry.
If the welcome step installed firefoxpwa and nothing else uses it, that goes too. It leaves your own Firefox and anything else you made untouched.

## Problems

- **The icon is not in the taskbar:** click the arrow at the right of the taskbar and drag the Calendar Desk icon out.
- **The taskbar button shows the wrong date:** it refreshes within a minute (and right after a time-zone change). If not, quit Calendar Desk from its menu and open it again.
- **"This installation package is not supported by this processor type":** that is the ARM64 file on an x64 PC; download the x64 file ([Which file](#which-file)). On an ARM PC the x64 file also works (Windows 11 runs it through emulation, a bit slower), but the ARM64 file is the better choice.
- Other questions: [Troubleshooting](troubleshooting.md).
