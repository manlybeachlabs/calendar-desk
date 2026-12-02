# Install Calendar Desk

Calendar Desk is a normal Mac app. You download one file, drag the app into Applications and open it. You do not need Python, Xcode or a copy of this repo. Live mode needs a few free tools; the welcome window installs them for you in a Terminal window that you click open (see [Requirements](#requirements-and-how-to-remove-them)).

Needs macOS 13 (Ventura) or later. Works on Apple silicon and Intel Macs.

**Read this first.** Calendar Desk's live mode is unofficial: it uses Google's web endpoint with your own sign-in, may conflict with Google's API terms, may stop working at any time, and you use it at your own risk. **Live updates (unofficial)** in Settings & More switches live mode off. Details: [README](../README.md#read-this-first).

## Install

1. Go to the [newest release](https://github.com/manlybeachlabs/calendar-desk/releases) and download `CalendarDesk-<version>.dmg` from "Assets".
2. Open the downloaded file. A window shows **Calendar Desk** and an **Applications** folder.

   ![The Calendar Desk disk image window](images/dmg.png)

3. Drag **Calendar Desk** onto **Applications**.
4. Eject the disk image (right-click it in Finder, **Eject**) and delete the download if you like.
5. Open **Applications** and double-click **Calendar Desk**. A welcome window opens. The first time, macOS may instead say it could not verify the app: click **Done** (not Move to Trash) and follow [First time you open it](#first-time-you-open-it-macos-warnings) just below.

Calendar Desk opens in its own window, with today's date on its Dock icon, and puts your next meeting in the menu bar.

Homebrew may print a note about its own analytics; `brew analytics off` turns them off. Calendar Desk sends nothing.

Next: the first-open warning, then the welcome window.

## First time you open it (macOS warnings)

macOS checks apps that came from the internet before it opens them. A build that Apple has notarized opens after one "Are you sure?" click. Until a release is notarized, macOS asks you to approve Calendar Desk in System Settings, which takes a few more clicks and needs an administrator password. Each release's notes say whether that build is notarized. It does not mean the file is damaged.

**macOS 15 (Sequoia) and later**

1. Double-click **Calendar Desk**. macOS says "Apple could not verify Calendar Desk is free of malware" and offers **Move to Trash** (the default button) and **Done**. Click **Done**.
2. Open **System Settings > Privacy & Security** and scroll down to the **Security** section.
3. Next to "Calendar Desk was blocked", click **Open Anyway**. Confirm in the next dialog, then enter your Mac password (an administrator account). A standard (non-admin) user cannot continue: ask an administrator to do this step.
4. Open **Calendar Desk** again.

Right-clicking the app and choosing Open no longer works on macOS 15 and later.

**macOS 13 and 14**

Control-click **Calendar Desk** in **Applications**, choose **Open**, then click **Open** in the dialog. macOS remembers your choice, and next time a double-click works. (We have tested the macOS 15 and later steps; this older route we have not.)

If you prefer Terminal and trust the download, this removes the "from the internet" flag, so macOS does not ask:

```bash
xattr -dr com.apple.quarantine "/Applications/Calendar Desk.app"
```

## The welcome window

One window, one button. The button changes by itself:

1. **Welcome, button and tiles.** Shown only when something is missing. The window says "First, a few free tools." and puts the big **Install in Terminal** button first, with "Opens Terminal and Apple's installer. Can take a while." Below the button is one small tile for each missing tool, built from the check, so the tiles are exactly what will be installed: **Apple Developer Tools** ("From Apple"; these are Apple's Command Line Tools), **Homebrew** ("Installs Mac tools"), **Firefox PWA** ("Calendar window") and **Firefox engine** ("From Mozilla"). The tiles are our own drawings, not the tools' logos. The small print says "All well known. Your password stays hidden as you type." (when Apple's tools are not in the list it says "All open source and well known. ..."). The window shows no sizes; the sizes are in the table below, and the Terminal window prints what it downloads. The button opens a new Terminal window that runs the install script (below). While it runs the window says "Step 2 of 4: Homebrew. Follow the steps in Terminal.", ticks each finished tool, and the button is **Show Terminal**. When the script ends, Calendar Desk comes to the front by itself and shows the next step. If it stopped, the window says why: "This needs a Mac administrator account.", "No internet connection. Connect and try again.", "Apple's installer was closed. Try again and click Install.", "Apple's installer did not finish. Try again.", "Homebrew did not install.", "Firefox PWA did not install." or "The Firefox engine did not download. Try again.", and, for the Homebrew, Firefox PWA, engine and timeout cases (and any other), the note "The Terminal window shows what went wrong.", and the button is **Install in Terminal** again. At Apple's step the window says "Click Install in Apple's window." and the button is **Show Apple's Installer** (it brings Apple's window forward) If Calendar Desk runs from the disk image (or from where macOS put it without moving it), the window says "Drag Calendar Desk to Applications first, then open it from there." and offers no button until you do; closing that window quits the copy on the disk image so it can be ejected, and opening the copy in Applications takes over from it. If your Mac is almost out of space, the window says "Your Mac is almost out of space." and shows **Open Storage Settings…**; it carries on by itself when there is room.
2. **Sign In to Google…** Calendar Desk sets up its window, opens it on Google's sign-in page and watches for your sign-in. A line under the button says "Unofficial: Calendar Desk reads your calendar with this sign-in. It may stop working." When it sees the sign-in, the window says "You're all set. Calendar Desk is in your Dock, your next meeting in the menu bar." and waits for you to click **Done**.
3. **You're set.**

Reopen the window any time: choose **Settings & More…** in the Calendar Desk menu, then **Set Up Calendar Desk…**.

Live mode, with the Calendar window and your own sign-in, is the only route in the app, so Calendar Desk needs these tools. If you do not want to install them, do not use Calendar Desk.

## Why Terminal?

Calendar Desk opens Terminal for the install on purpose:

- You see exactly what runs, step by step, and you can read the script first (below).
- The installers ask for your Mac password in Terminal, as they normally do. Calendar Desk never asks for it, never sees it, and never runs the install in the background.

## Requirements and how to remove them

Per feature (the first-run window shows these as tiles, without sizes):

| Feature | Needs | Disk | How to remove |
|---|---|---|---|
| Live updates and the Calendar Desk window | Apple's **Command Line Tools** (needed by Homebrew; macOS shows its own installer; only if missing) | about 1 GB | Leave them (other tools use them), or follow Apple's steps to remove them |
| | **Homebrew**, the standard Mac package manager (only if you do not have it) | varies (not measured) | Homebrew's own uninstall script: <https://github.com/Homebrew/install#uninstall-homebrew> |
| | **Firefox PWA** (`firefoxpwa`), free and open source: runs Google Calendar as its own Mac app | small | `brew uninstall firefoxpwa` |
| | **Firefox engine**, downloaded from Mozilla by Firefox PWA | about 530 MB | delete the folder `~/Library/Application Support/firefoxpwa` (this also removes the Calendar Desk window's profile, your Google sign-in in it, and its settings) |

Nothing else is installed. Calendar Desk itself never runs these steps in the background and never sees your password: the steps run in the Terminal window that you open with the button.

To remove the Calendar Desk window but keep the tools: `firefoxpwa site list` shows its id, then `firefoxpwa site uninstall <id>`.

## What the install script does

When you click **Install in Terminal**, Calendar Desk writes `Calendar Desk Setup.command` into its settings folder (`~/.config/manly-calendar/`, mode 755) and opens it with Terminal. It is plain bash. This is the version for a Mac that has none of the tools; on yours, only the missing steps are listed in the header, and each step is skipped when it is already done, so running it twice is safe. The real file has your full folder path where this copy has `$HOME`. `CalendarDesk --print-install-script` prints the current version.

```bash
#!/bin/bash
# Calendar Desk: installs what the Calendar window needs. Written by Calendar Desk and opened in a new Terminal window.
# It installs only this:
#   - Apple Developer Tools: From Apple
#   - Homebrew: Installs Mac tools
#   - Firefox PWA: Calendar window
#   - Firefox engine: From Mozilla
# Nothing else is installed. Terminal may ask for your password.
# Safe to run again: steps that are already done are skipped.
SETUP='$HOME/.config/manly-calendar/Calendar Desk Setup.command'
MARKER='$HOME/.config/manly-calendar/CalendarDesk-install.running'
STEP='$HOME/.config/manly-calendar/CalendarDesk-install.step'
FAILED='$HOME/.config/manly-calendar/CalendarDesk-install.failed'
trap 'rm -f "$MARKER"' EXIT
rm -f "$STEP" "$FAILED"
touch "$MARKER" '$HOME/.config/manly-calendar/CalendarDesk-install.started'
export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"

stop() {
  echo "$1" > "$FAILED"
  echo
  echo "$2"
  echo "Close this window, then press Install in Terminal in Calendar Desk to try again."
  echo
  echo "(For experts: bash "$SETUP")"
  exit 1
}

echo 'Setting up Calendar Desk. This takes a while. You can leave it running.'
echo

id -Gn | grep -qw admin || stop admin "This needs a Mac administrator account."
curl -fsI https://github.com >/dev/null || stop network "No internet connection. Connect and try again."

echo clt > "$STEP"
if xcode-select -p >/dev/null 2>&1; then
  echo 'Apple Developer Tools: already installed. Skipping.'
else
  echo 'Step 1 of 4: Apple Developer Tools (Apple'\''s command line tools). macOS opens its own installer window: click Install (not Get Xcode) and wait.'
  echo "Not visible? It can hide behind this window: click its icon in the Dock."
  xcode-select --install >/dev/null 2>&1
  # Apple's dialog opens behind Terminal; asking its app to open again brings it to the front (it is already running: no second install)
  sleep 2; open -b com.apple.dt.CommandLineTools.installondemand >/dev/null 2>&1 || true
  waited=0; gone=0
  until xcode-select -p >/dev/null 2>&1; do
    sleep 5; waited=$((waited + 5))
    # closed without installing: no installer process for 15 seconds in a row
    if pgrep -f "Install Command Line Developer Tools" >/dev/null 2>&1 || pgrep -x installondemand >/dev/null 2>&1; then gone=0; else gone=$((gone + 5)); fi
    if [ "$gone" -ge 15 ] && ! xcode-select -p >/dev/null 2>&1; then stop clt-cancelled "Apple's installer was closed before it finished."; fi
    [ "$waited" -ge 1800 ] && stop clt-timeout "Apple's Command Line Tools did not finish installing."
  done
fi

echo brew > "$STEP"
if command -v brew >/dev/null 2>&1; then
  echo 'Homebrew: already installed. Skipping.'
else
  echo "Type your Mac password and press Return. Nothing shows while you type; that is normal."
  sudo -v || stop admin "This needs a Mac administrator account and its password."
  echo 'Step 2 of 4: installing Homebrew with Homebrew'\''s own installer.'
  NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" || stop brew "Homebrew did not install."
  if ! command -v brew >/dev/null 2>&1; then
    for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$b" ] && eval "$("$b" shellenv)"; done
  fi
  command -v brew >/dev/null 2>&1 || stop brew "Homebrew did not install."
  echo 'Calendar Desk does not need the "Next steps" or the note above. You can ignore them.'
fi

echo firefoxpwa > "$STEP"
if command -v firefoxpwa >/dev/null 2>&1; then
  echo 'Firefox PWA: already installed. Skipping.'
else
  echo 'Step 3 of 4: installing Firefox PWA with Homebrew.'
  brew install firefoxpwa || stop pwa "Firefox PWA did not install."
  echo 'Calendar Desk does not need the "Next steps" or the note above. You can ignore them.'
fi

echo runtime > "$STEP"
if [ -d "$HOME/Library/Application Support/firefoxpwa/runtime/Firefox.app" ]; then
  echo 'Firefox engine: already installed. Skipping.'
else
  echo 'Step 4 of 4: downloading the Firefox engine from Mozilla.'
  firefoxpwa runtime install || stop runtime "The Firefox engine did not download."
fi

echo
echo "All set. You can close this Terminal window. Returning to Calendar Desk…"
open -b com.manlybeachlabs.calendar
```

You can read it, run it yourself (`bash "$HOME/.config/manly-calendar/Calendar Desk Setup.command"`) or install the same things by hand: `brew install firefoxpwa` and `firefoxpwa runtime install`.

## Check your download (optional)

Each release has a `CalendarDesk-<version>.dmg.sha256` file next to the DMG. Put both in the same folder and run:

```bash
shasum -a 256 -c CalendarDesk-<version>.dmg.sha256
```

It should print `CalendarDesk-<version>.dmg: OK`. This proves the file is the one that was published. The source code is in this repo, and you can build the app yourself: see [For developers](../README.md#for-developers).

## Settings & More

Choose **Settings & More…** in the Calendar Desk menu (`⌘,`). One page, no tabs:

- **Open at login** (off by default) and **Live updates (unofficial)** (on by default; help line: "Asks Google's web service with your sign-in. May stop working. Off: no meetings in the menu.").
- **Set Up Calendar Desk…**.
- **Made by Manly Beach Labs** ("More free apps for your Mac."): Website, Follow on X and GitHub.
- At the top: the icon, the name, the version and a **What's new** link.

The menu itself has **Refresh Now**, **Open Calendar Desk**, **Settings & More…**, then **Visit Manly Beach Labs**, **Follow Manly Beach Labs on X** and **View Calendar Desk on GitHub**, and **Quit Calendar Desk**.

## Start at login

Calendar Desk does not start at login by default, and nothing switches it on for you. To turn it on, choose **Settings & More…** in the Calendar Desk menu and switch on **Open at login**. One switch starts both parts: the menu bar item and the Calendar window (the window starts hidden, not in front). Do not use the Dock's Options > Open at Login as well: that adds a second login item with the same name. If macOS needs your OK, the box stays off and Calendar Desk shows "macOS needs your OK" with an **Open Login Items** button; the pane is **System Settings > General > Login Items & Extensions** (**Login Items** on macOS 13 and 14).

## Update

Download the new DMG and drag **Calendar Desk** onto **Applications** again (choose **Replace**). Your settings stay. Calendar Desk does not check for updates by itself, so watch the [releases page](https://github.com/manlybeachlabs/calendar-desk/releases).

## Uninstall

There is no uninstall button; you remove Calendar Desk by hand. Four steps, in this order:

1. **Switch off Open at login** (only if you switched it on): in **Settings & More…** untick **Open at login**. If you skip this, remove the entry yourself in **System Settings > General > Login Items & Extensions** (**Login Items** on macOS 13 and 14).
2. **Quit** with **Quit Calendar Desk** in the menu bar menu. This also closes the Calendar window.
3. **Move the app to the Trash:** in Finder, open **Applications** and drag **Calendar Desk** to the Trash. This is not enough on its own: step 4 removes the second "Calendar Desk" that stays behind.
4. **Remove the Calendar Desk window.** It is a separate small app that Firefox PWA made: its own app in the Applications folder of your home folder, also named **Calendar Desk** (an early build may have named it **Calendar**). Without Terminal: in Finder choose **Go > Home**, open **Applications** and drag **Calendar Desk** to the Trash. The clean way is Firefox PWA's own command, in Terminal:

   ```bash
   firefoxpwa site list
   firefoxpwa site uninstall <id>
   ```

   `site list` prints each web app with its id; use the id of the site named **Calendar Desk** (its address is calendar.google.com; an early build may show Google Calendar or Calendar). This removes the window app and its profile, which holds your Google sign-in in that window. If **Calendar Desk** is still in that folder afterwards, drag it to the Trash. If the `firefoxpwa` command is not found, drag **Calendar Desk** from the Applications folder of your home folder to the Trash instead, and delete the folder `~/Library/Application Support/firefoxpwa` if you do not use Firefox PWA for anything else (it holds the window's profile, with your Google sign-in in it).

Optional:

- **Your Calendar Desk settings** (your Live updates choice, the saved web key, the log and the install script): `rm -r "$HOME/.config/manly-calendar"`. An early build's folder is separate and Calendar Desk never touches it; see [troubleshooting](troubleshooting.md).
- **The tools** (Homebrew, Firefox PWA and the Firefox engine) are kept unless you remove them, because other apps may use them. See [Requirements and how to remove them](#requirements-and-how-to-remove-them).

Your Google account and calendars are not changed by any of this.
