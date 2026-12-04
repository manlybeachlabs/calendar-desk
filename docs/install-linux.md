# Install Calendar Desk on Linux

On a Mac or Windows? See [Install on a Mac](install-macos.md) or [Install on Windows](install-windows.md).

Calendar Desk for Linux is a normal desktop app. You download one package, install it, and open it. Your next meeting sits in the tray, and the Calendar opens in its own window with today's date on its taskbar icon. This is a beta.

**Read this first.** Calendar Desk's live mode is unofficial: it uses Google's web endpoint with your own sign-in, may conflict with Google's API terms, may stop working at any time, and you use it at your own risk. **Live updates** in Settings switches live mode off. Details: [README](../README.md#read-this-first).

## Which file

First, your processor: run `uname -m` in a terminal. `x86_64` means a usual Intel or AMD computer; `aarch64` means an ARM computer (for example a Raspberry Pi 5 or an ARM laptop). Then find your system:

| System | Versions | x86_64 (Intel, AMD) | aarch64 (ARM) | Install with | Known gaps |
| --- | --- | --- | --- | --- | --- |
| Ubuntu | 24.04 LTS and later | [CalendarDesk-0.3.1-linux-x86_64.deb](https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.1/CalendarDesk-0.3.1-linux-x86_64.deb) | [CalendarDesk-0.3.1-linux-aarch64.deb](https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.1/CalendarDesk-0.3.1-linux-aarch64.deb) | `sudo apt install ./<file>.deb` | |
| Debian | 13 (trixie) and later | the same .deb | the same aarch64 .deb | `sudo apt install ./<file>.deb` | GNOME needs the AppIndicator extension for the tray ([how](#the-tray)) |
| Linux Mint | 22 (22, 22.1, 22.2) | the same .deb | no ARM version of Mint exists | `sudo apt install ./<file>.deb` | |
| Fedora | 41, 42 and later | [CalendarDesk-0.3.1-linux-x86_64.rpm](https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.1/CalendarDesk-0.3.1-linux-x86_64.rpm) | [CalendarDesk-0.3.1-linux-aarch64.rpm](https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.1/CalendarDesk-0.3.1-linux-aarch64.rpm) | `sudo dnf install ./<file>.rpm` | GNOME needs the AppIndicator extension for the tray ([how](#the-tray)) |
| openSUSE | Tumbleweed | [CalendarDesk-0.3.1-linux-x86_64.rpm](https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.1/CalendarDesk-0.3.1-linux-x86_64.rpm) (the same file as Fedora; the 0.3.0 .rpm was for Fedora only) | the same aarch64 .rpm | `sudo zypper install --allow-unsigned-rpm ./<file>.rpm` | The welcome window cannot install Firefox PWA for you yet: install it first ([how](#opensuse-arch-and-others-firefox-pwa-first)) |
| Arch, Manjaro, EndeavourOS | current | [CalendarDesk-0.3.1-linux-x86_64.tar.gz](https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.1/CalendarDesk-0.3.1-linux-x86_64.tar.gz) | [CalendarDesk-0.3.1-linux-aarch64.tar.gz](https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.1/CalendarDesk-0.3.1-linux-aarch64.tar.gz) (Arch Linux ARM not tried) | [the .tar.gz steps](#other-linux-systems-the-targz) | Firefox PWA first: `sudo pacman -S firefoxpwa` |
| Other systems with glibc (Gentoo, Void, Solus…) | with GTK 4.10+ and libadwaita 1.4+ | the x86_64 .tar.gz | the aarch64 .tar.gz | [the .tar.gz steps](#other-linux-systems-the-targz) | Firefox PWA first |

**Not supported:** Ubuntu 22.04 and Debian 12 (their GTK 4 and libadwaita are too old, so the package does not install), Linux Mint 21, systems without glibc (Alpine), and 32-bit systems.

**Tested:** from 0.3.1 on, every x86_64 file is installed, started (`calendar-desk --version` and a self-check) and removed again on each system in the table before a release. The aarch64 files are built and checked for ARM, and the app's tests pass, but they have not been installed on an ARM computer yet; on ARM, the Calendar window (Firefox PWA with Mozilla's Firefox for ARM) has not been tried.

The desktop can be GNOME, KDE Plasma or Cinnamon (XFCE works too, with its status notifier plugin). Other versions and the checksums (`SHA256SUMS`) are on the [releases page](https://github.com/manlybeachlabs/calendar-desk/releases): run `sha256sum <file>` and compare.

## Install

**Ubuntu, Linux Mint, Debian**

```sh
sudo apt install ./CalendarDesk-0.3.1-linux-x86_64.deb
```

**Fedora**

```sh
sudo dnf install ./CalendarDesk-0.3.1-linux-x86_64.rpm
```

**openSUSE Tumbleweed** (the .rpm is not signed, so zypper needs to be told it is fine):

```sh
sudo zypper install --allow-unsigned-rpm ./CalendarDesk-<version>-linux-x86_64.rpm
```

You can also double-click a .deb or .rpm and choose your software center. Then open **Calendar Desk** from the applications menu.

### Other Linux systems: the .tar.gz

For Arch and every other system with glibc, GTK 4.10 or later and libadwaita 1.4 or later. No root needed: it installs for you, in `~/.local`.

```sh
sudo pacman -S gtk4 libadwaita icu firefoxpwa        # Arch, Manjaro, EndeavourOS: what it needs
tar -xzf CalendarDesk-<version>-linux-x86_64.tar.gz
cd calendar-desk-<version>-x86_64
./install.sh                                         # for you; or: sudo ./install.sh --system  (for everyone, in /usr/local)
```

`install.sh` says whether a library is missing. Open **Calendar Desk** from the applications menu.

### openSUSE, Arch and others: Firefox PWA first

The welcome window installs Firefox PWA by itself only with apt or dnf (Ubuntu, Debian, Mint, Fedora). Elsewhere, install it once before you click **Install** in the welcome window:

- **Arch, Manjaro, EndeavourOS:** `sudo pacman -S firefoxpwa`
- **openSUSE:** download `firefoxpwa-<version>-1.x86_64.rpm` (or `.aarch64.rpm`) from [Firefox PWA's releases](https://github.com/filips123/PWAsForFirefox/releases/latest) and run `sudo zypper install --allow-unsigned-rpm ./firefoxpwa-*.rpm`
- **Gentoo:** the GURU overlay's `www-plugins/firefoxpwa`; others: [Firefox PWA's install page](https://pwasforfirefox.filips.si/installation/requirements/)

## The welcome window

The first time, a welcome window checks for two free tools and installs them for you when you click **Install**:

- **Firefox PWA**, which runs the Calendar in its own window. This is a small package, so your system asks for your password once.
- **Firefox**, from Mozilla, as the engine of that window. It installs for your account only.

Then click **Sign In to Google** and sign in as usual in the Calendar window. Calendar Desk never sees your password.

## Using Calendar Desk on Linux

- **Tray:** your next meeting and the minutes left. Click it for today and tomorrow, **Join** for every call, the meeting's documents, **Refresh Now**, **Open Calendar Desk**, **Check for Updates…**, **Settings & More…** and **Quit Calendar Desk**.
- **Calendar window:** Google Calendar in its own window. Its icon on the dock or taskbar shows the weekday and the day, in light or dark colours to match your desktop, and changes by itself after midnight and when the computer wakes up.
- **Reminders:** see [Reminders](#reminders).
- **Updates:** see [Update](#update).

### The tray

- **Ubuntu, Linux Mint, KDE Plasma (openSUSE's usual desktop):** the tray works as it is.
- **Fedora and Debian (GNOME):** GNOME does not show tray icons until you add the AppIndicator extension. Until then Calendar Desk shows a small window with your next meetings, your main actions and these steps, and reminders still appear as notifications:

  ```sh
  sudo dnf install gnome-shell-extension-appindicator      # Fedora
  sudo apt install gnome-shell-extension-appindicator      # Debian
  gnome-extensions enable "$(gnome-extensions list | grep -i appindicator)"
  ```

  Log out and in again. The small window goes away once the tray icon shows. In the window, **Don't show this again** hides it for good.

### The date icon

The Calendar window's icon on the dock or taskbar shows the weekday and the day, in light or dark colours to match your desktop. It changes by itself after midnight and when the computer wakes up, within a few seconds, without closing the window.

### Reminders

On GNOME with Wayland a reminder is a desktop notification with **Join** and **Dismiss**, because GNOME does not let apps place their own windows. On KDE Plasma, Cinnamon and X11 it is a small window at the top right. When a meeting starts, a full-screen card with **Join**, **Snooze** and **Dismiss** appears (you can turn it off in Settings).

## Update

Calendar Desk does not update itself on Linux, and there is no apt, dnf or zypper repository. **Check for Updates…** in the tray menu shows the version you have and has **Open Releases Page**. Download the newer file there and install it the same way as above, over the old one; your settings stay. With the .tar.gz, unpack the new one and run its `install.sh` again.

## Remove

```sh
sudo apt remove calendar-desk                    # Ubuntu, Linux Mint, Debian
sudo dnf remove calendar-desk                    # Fedora
sudo zypper remove calendar-desk                 # openSUSE
~/.local/lib/calendar-desk/uninstall.sh          # the .tar.gz (sudo /usr/local/lib/calendar-desk/uninstall.sh if you used --system)
```

Removing it also removes your Calendar Desk settings, the open-at-login entry and the Calendar window. Firefox PWA and Firefox stay, because other apps may use them. To remove them too, run `firefoxpwa runtime uninstall` and then remove the `firefoxpwa` package.

## Troubleshooting

- **No tray icon on GNOME:** see [The tray](#the-tray).
- **"package architecture (arm64) does not match system" or "nothing provides":** you have the file for the other processor or another system; see [Which file](#which-file).
- **The icon on the taskbar looks old:** it refreshes within a few seconds of midnight. If it does not, close and open the Calendar window once.
- **More help:** [Troubleshooting](troubleshooting.md).
