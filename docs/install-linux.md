# Install Calendar Desk on Linux

On a Mac or Windows? See [Install on a Mac](install.md) or [Install on Windows](install-windows.md).

Calendar Desk for Linux is a normal desktop app. You download one package, install it, and open it. Your next meeting sits in the tray, and the Calendar opens in its own window with today's date on its taskbar icon. This is a beta: it works the same way as the Mac app, and the Linux download is new.

**Read this first.** Calendar Desk's live mode is unofficial: it uses Google's web endpoint with your own sign-in, may conflict with Google's API terms, may stop working at any time, and you use it at your own risk. **Live updates** in Settings switches live mode off. Details: [README](../README.md#read-this-first).

## What you need

| Your computer | Package |
| --- | --- |
| Ubuntu 24.04 or later, Linux Mint 22 or later (Cinnamon), Debian 13 or later | [CalendarDesk-0.3.0-linux-x86_64.deb](https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.0/CalendarDesk-0.3.0-linux-x86_64.deb) |
| Fedora 40 or later | [CalendarDesk-0.3.0-linux-x86_64.rpm](https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.0/CalendarDesk-0.3.0-linux-x86_64.rpm) |

Both are for 64-bit Intel and AMD computers. The desktop can be GNOME, KDE Plasma or Cinnamon. The package needs GTK 4.10 or later and libadwaita 1.4 or later, which these systems already have. Ubuntu 22.04 and Debian 12 ship older versions of both, so the package will not install there.

Download the file from the table above, or another version from the [releases page](https://github.com/manlybeachlabs/calendar-desk/releases). Next to each file is its checksum (`sha256`): to check your download, run `sha256sum CalendarDesk-0.3.0-linux-x86_64.deb` and compare.

## Install

**Ubuntu, Linux Mint, Debian**

```sh
sudo apt install ./CalendarDesk-0.3.0-linux-x86_64.deb
```

**Fedora**

```sh
sudo dnf install ./CalendarDesk-0.3.0-linux-x86_64.rpm
```

You can also double-click the file and choose your software center. Then open **Calendar Desk** from the applications menu.

## Update

Calendar Desk does not update itself on Linux, and there is no apt or dnf repository. **Check for Updates…** in the tray menu shows the version you have and has **Open Releases Page**. Download the newer .deb or .rpm there and install it the same way as above, over the old one; your settings stay.

## The welcome window

The first time, a welcome window checks for two free tools and installs them for you when you click **Install**:

- **Firefox PWA**, which runs the Calendar in its own window. This is a small package, so your system asks for your password once.
- **Firefox**, from Mozilla, as the engine of that window. It installs for your account only.

Then click **Sign In to Google** and sign in as usual in the Calendar window. Calendar Desk never sees your password.

## The tray

- **Ubuntu, Linux Mint, KDE Plasma:** the tray works as it is.
- **Fedora (GNOME):** GNOME does not show tray icons until you add the AppIndicator extension. Until then Calendar Desk shows a small window with your next meetings, your main actions and these steps, and reminders still appear as notifications:

  ```sh
  sudo dnf install gnome-shell-extension-appindicator
  gnome-extensions enable "$(gnome-extensions list | grep -i appindicator)"
  ```

  Log out and in again. The small window goes away once the tray icon shows. In the window, **Don't show this again** hides it for good.

## The date icon

The Calendar window's icon on the dock or taskbar shows the weekday and the day, in light or dark colours to match your desktop. It changes by itself after midnight and when the computer wakes up, within a few seconds, without closing the window.

## Reminders

On GNOME with Wayland a reminder is a desktop notification with **Join** and **Dismiss**, because GNOME does not let apps place their own windows. On KDE Plasma, Cinnamon and X11 it is a small window at the top right. When a meeting starts, a full-screen card with **Join**, **Snooze** and **Dismiss** appears (you can turn it off in Settings).

## Remove

```sh
sudo apt remove calendar-desk      # Ubuntu, Linux Mint, Debian
sudo dnf remove calendar-desk      # Fedora
```

Removing the package also removes your Calendar Desk settings, the open-at-login entry and the Calendar window. Firefox PWA and Firefox stay, because other apps may use them. To remove them too, run `firefoxpwa runtime uninstall` and then remove the `firefoxpwa` package.

## Troubleshooting

- **No tray icon on GNOME:** see [The tray](#the-tray).
- **The icon on the taskbar looks old:** it refreshes within a few seconds of midnight. If it does not, close and open the Calendar window once.
- **More help:** [Troubleshooting](troubleshooting.md).
