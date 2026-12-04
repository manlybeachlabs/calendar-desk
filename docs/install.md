# Install Calendar Desk on a Mac

On Windows or Linux? See [Install on Windows](install-windows.md) or [Install on Linux](install-linux.md).

Calendar Desk is a normal Mac app. You download one file, drag the app into Applications and open it. You do not need Python, Xcode, Homebrew or a copy of this repo. The one thing it needs besides itself is Mozilla's Firefox: the welcome window downloads it for you, inside the window, when you click **Install**. It takes a minute or two, needs no administrator account and asks for no Mac password (see [Requirements](#requirements-and-how-to-remove-them)).

Needs macOS 13 (Ventura) or later. Works on Apple silicon and Intel Macs.

**Read this first.** Calendar Desk's live mode is unofficial: it uses Google's web endpoint with your own sign-in, may conflict with Google's API terms, may stop working at any time, and you use it at your own risk. **Live updates** in Settings & More switches live mode off. Details: [README](../README.md#read-this-first).

## Install

1. Download [CalendarDesk-0.3.0.dmg](https://github.com/manlybeachlabs/calendar-desk/releases/download/v0.3.0/CalendarDesk-0.3.0.dmg) (the newest version; other versions and the checksums are on the [releases page](https://github.com/manlybeachlabs/calendar-desk/releases)).
2. Open the downloaded file. A window shows **Calendar Desk** and an **Applications** folder.

   ![The Calendar Desk disk image window](images/dmg.png)

3. Drag **Calendar Desk** onto **Applications**.
4. Eject the disk image (right-click it in Finder, **Eject**) and delete the download if you like.
5. Open **Applications** and double-click **Calendar Desk**. A welcome window opens. The first time, macOS may instead say it could not verify the app: click **Done** (not Move to Trash) and follow [First time you open it](#first-time-you-open-it-macos-warnings) just below.

Calendar Desk opens in its own window, with today's date on its Dock icon, and puts your next meeting in the menu bar.

The download is about 12 MB. Next: the first-open warning, then the welcome window.

## First time you open it (macOS warnings)

macOS checks apps that came from the internet before it opens them. Calendar Desk 0.2.0 and later are signed and notarized by Apple (each release's notes say whether that build is): the first time you open it, macOS only asks whether you want to open an app downloaded from the internet. Click **Open**, and that's it.

Older builds that were not notarized (before 0.2.0) need a few more clicks and an administrator password. It does not mean the file is damaged:

**macOS 15 (Sequoia) and later, a build that is not notarized**

1. Double-click **Calendar Desk**. macOS says "Apple could not verify Calendar Desk is free of malware" and offers **Move to Trash** (the default button) and **Done**. Click **Done**.
2. Open **System Settings > Privacy & Security** and scroll down to the **Security** section.
3. Next to "Calendar Desk was blocked", click **Open Anyway**. Confirm in the next dialog, then enter your Mac password (an administrator account). A standard (non-admin) user cannot continue: ask an administrator to do this step.
4. Open **Calendar Desk** again.

Right-clicking the app and choosing Open no longer works on macOS 15 and later.

**macOS 13 and 14, a build that is not notarized**

Control-click **Calendar Desk** in **Applications**, choose **Open**, then click **Open** in the dialog. macOS remembers your choice, and next time a double-click works. (We have tested the macOS 15 and later steps; this older route we have not.)

If you prefer Terminal and trust the download, this removes the "from the internet" flag, so macOS does not ask:

```bash
xattr -dr com.apple.quarantine "/Applications/Calendar Desk.app"
```

## The welcome window

![The welcome window: Calendar Desk's purple, "Welcome to Calendar Desk!", one line about the free Firefox download from Mozilla, and one Install button](images/first-run.png)

One window in Calendar Desk's purple, one big welcome line, one button. The button changes by itself:

1. **Welcome and button.** Shown only when something is missing. On a new Mac that is one thing: under "Welcome to Calendar Desk!" the window says "First, one free download: Firefox, from Mozilla." above the white **Install** button (Return presses it). There is no Apple Developer Tools, no Homebrew, no administrator account and no Mac password: a standard (non-administrator) account can install it.
   **Install** switches the same window to the **installing stage**, like a classic setup program, with no Terminal window:
   - a title, "Setting up Calendar Desk", one plain status line such as "Downloading the Firefox engine… 42 %" and a slim progress bar under it that follows the download;
   - **Show details** opens a small read-only console that shows what the setup prints, live, and **Hide details** folds it away (it opens by itself when the setup asks for a password, on a developer build);
   - **Cancel** asks "Stop the setup?" once, then stops the setup and everything it started. The window says "The setup was stopped. Press Install to start again.";
   - **Open in Terminal instead** stops the run and runs the same setup in a Terminal window. The window then says "Installing in Terminal…" and the button is **Show Terminal**.

   What Install does: it downloads Mozilla's own Firefox from Mozilla's official link (`https://download.mozilla.org/?product=firefox-latest-ssl&os=osx`; today Firefox 161.0.1, a download of about 167 MB), checks it against Mozilla's signature (Mozilla's Apple-issued Developer ID, Team ID 43AQ936H96, the name `org.mozilla.firefox` and the passkey entitlement) and uses it only when it matches. Anything else is deleted and not used. A dropped connection does not start the download over: it continues where it stopped. The window waits by itself while the disk has less than about 2 GB free.

   Closing the window does not stop the setup; the menu bar item keeps it, and opening the welcome window again (**Settings & More…**, then **Set Up Calendar Desk…**) shows the same stage. When the setup ends, Calendar Desk checks again and shows the next step by itself. If it stopped, the window says why: "No internet connection. Connect and try again.", "Mozilla's download site did not answer. Try again later.", "Your Mac is out of space. Free some space and try again." or "The Firefox engine did not download. Try again." (this one with the note "The setup log in the settings folder shows what went wrong."; the file is `Calendar Desk Setup.log`), and the button is **Install** again. If Calendar Desk runs from the disk image (or from where macOS put it without moving it), the window says "Drag Calendar Desk to Applications first, then open it from there." and offers no button until you do; closing that window quits the copy on the disk image so it can be ejected, and opening the copy in Applications takes over from it. If your Mac is almost out of space, the window says "Your Mac is almost out of space." and shows **Open Storage Settings…**; it carries on by itself when there is room.
2. **Sign In to Google…** Calendar Desk sets up its window, opens it on Google's sign-in page and watches for your sign-in. When it sees the sign-in, the window says "You're all set. Calendar Desk is in your Dock, your next meeting in the menu bar." and waits for you to click **Done**.
3. **You're set.**

Reopen the window any time: choose **Settings & More…** in the Calendar Desk menu, then **Set Up Calendar Desk…**.

Live mode, with the Calendar window and your own sign-in, is the only route in the app, so Calendar Desk needs Firefox. If you do not want to download it, do not use Calendar Desk.

How long it takes, measured on a Mac with no Apple tools and no Homebrew: from **Install** to the **Sign In to Google…** step, plus the setup of the Calendar Desk window, 63 seconds on a 50 Mbit/s connection (44 seconds to download and install, 19 seconds of setup); the download step alone took about 43 seconds at about 260 Mbit/s.

A build of Calendar Desk without its own firefoxpwa (a developer build) still offers the older route in the same window: Apple's Developer Tools, Homebrew and firefoxpwa, with a Mac password. Release builds, which is what you download, always carry firefoxpwa.

## Why inside the window, and why Terminal is still there

Calendar Desk runs the setup in a small console inside its own window, so you can watch every line it prints and read the script first (below).

- No Mac password is asked for the usual install. Calendar Desk never installs anything in the background on its own.
- The console is read-only. It is not a shell: you cannot type commands into it.
- **Open in Terminal instead** runs the same script in Terminal.app, where you can type as usual. Use it if you prefer Terminal or want to see the output in your own window.

The download is built to survive a bad connection. A dropped connection resumes the same file where it stopped (up to six tries in a row with no progress, with growing waits), and the file is checked (Mozilla's signature) before it is used. If everything still fails on the network, the window says "No internet connection. Connect and try again."

## Requirements and how to remove them

| Feature | Needs | Disk | How to remove |
|---|---|---|---|
| Live updates and the Calendar Desk window | **firefoxpwa** 2.20.1 ([PWAsForFirefox](https://pwasforfirefox.filips.si/), free and open source, MPL-2.0): runs Google Calendar as its own Mac app. It is inside Calendar Desk, nothing to install | inside the app (the app is about 26 MB) | goes with the app |
| | **Firefox engine**, Mozilla's own Firefox, downloaded from Mozilla once (about 167 MB). Calendar Desk keeps one copy, `~/Library/Application Support/Calendar Desk/Engine/Firefox.app`. firefoxpwa's copy, `~/Library/Application Support/firefoxpwa/runtime/Firefox.app`, is made as an APFS clone of it: on the Mac's usual disk format it shares the disk space, on other formats it is a real copy | about 570 MB added in all (the Google profile grows after you sign in) | delete the folder `~/Library/Application Support/Calendar Desk`, and the folder `~/Library/Application Support/firefoxpwa` (this also removes the Calendar Desk window's profile, your Google sign-in in it, and its settings) |

Nothing else is installed: no Apple Developer Tools (Command Line Tools), no Homebrew, no administrator account. The downloaded disk image is deleted after the install (while it downloads it waits in `~/Library/Caches/CalendarDesk`). Calendar Desk keeps no password anywhere: it asks for none.

To remove the Calendar Desk window but keep the rest, use the two `firefoxpwa` commands in [Uninstall](#uninstall), step 4.

Firefox is Mozilla's, used under Mozilla's own terms. Calendar Desk does not redistribute it: each person downloads it from Mozilla.

## Updating from 0.2.0

Install 0.2.1 as in [Update](#update). It keeps your Firefox profile and your Google sign-in, installs nothing again and removes nothing of Homebrew's. From then on Calendar Desk uses its own firefoxpwa. If you had 0.2.0, Homebrew's firefoxpwa, Homebrew and Apple's tools stay installed. Once you have opened Calendar Desk 0.2.1 once, you can remove them yourself if nothing else on your Mac needs them, for example `brew uninstall firefoxpwa`.

Homebrew may print a note about its own analytics; `brew analytics off` turns them off. Calendar Desk sends nothing.

Calendar Desk always uses the firefoxpwa inside it, by its full path, even when Homebrew has one (newer, or built for Intel Macs only, as an Intel Homebrew in `/usr/local` from an older Mac is). At its start it points the Calendar Desk window at its own copy, with the same profile, tabs and Google sign-in; Homebrew's copy is left installed.

## What the install script does

When you click **Install**, Calendar Desk writes `Calendar Desk Setup.command` into its settings folder (`~/.config/manly-calendar/`, mode 755) and runs it in the console of the welcome window (**Open in Terminal instead** opens the same file with Terminal). It is plain bash. On a normal install only the Firefox engine step is listed and the steps for Apple's tools and Homebrew are left out. The copy below is the longest version, the one for a developer build on a Mac that has none of the tools (it still offers the older Homebrew route). Each step is skipped when it is already done, so running it twice is safe. The real file has your full folder path where this copy has `$HOME`. `CalendarDesk --print-install-script` prints the current version.

Two things to know when you read it. The lines starting with `emit` write short machine lines (`@@step`, `@@percent`, `@@done`, `@@fail`) to file descriptor 3, which the welcome window reads to draw the tile and the bar; in Terminal that descriptor is closed and they are skipped. And the Apple tools step follows the `softwareupdate` route of [Homebrew's install.sh](https://github.com/Homebrew/install/blob/HEAD/install.sh) (BSD 2-Clause; the notice is in [THIRD-PARTY-NOTICES.md](../THIRD-PARTY-NOTICES.md)).

```bash
#!/bin/bash
# Calendar Desk: installs what the Calendar window needs. Written by Calendar Desk; it runs in the Welcome window (or in Terminal).
# It installs only this:
#   - Apple Developer Tools: From Apple
#   - Homebrew: Installs Mac tools
#   - Firefox PWA: Calendar window
#   - Firefox engine: From Mozilla
# Nothing else is installed. The Firefox engine is Mozilla's own Firefox, downloaded from Mozilla and checked against Mozilla's
# signature before use; it goes into your user folder, so no password is needed for it. Apple's tools and Homebrew (only when listed
# above): in the Welcome window macOS asks for your password in its own window (Calendar Desk never sees it); in Terminal, sudo asks.
# Safe to run again: steps that are already done are skipped.
# The Apple tools step follows the softwareupdate route of Homebrew's install.sh (BSD 2-Clause, Copyright Homebrew contributors;
# the notice is in THIRD-PARTY-NOTICES.md).
SETUP='$HOME/.config/manly-calendar/Calendar Desk Setup.command'
MARKER='$HOME/.config/manly-calendar/CalendarDesk-install.running'
STEP='$HOME/.config/manly-calendar/CalendarDesk-install.step'
FAILED='$HOME/.config/manly-calendar/CalendarDesk-install.failed'
trap 'exit 130' INT TERM HUP
trap cleanup EXIT
rm -f "$STEP" "$FAILED"
touch "$MARKER" '$HOME/.config/manly-calendar/CalendarDesk-install.started'
export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"
export HOMEBREW_DOWNLOAD_CONCURRENCY=auto HOMEBREW_CURL_RETRIES=5 HOMEBREW_NO_ENV_HINTS=1 HOMEBREW_NO_ASK=1 HOMEBREW_NO_COLOR=1

CACHE="$HOME/Library/Caches/CalendarDesk"
DMG="$CACHE/firefox.dmg"
PART="$DMG.part"
PARTURL="$PART.url"
SIZEFILE="$PART.size"
MOZ_URL='https://download.mozilla.org/?product=firefox-latest-ssl&os=osx'
MOZ_TEAM=43AQ936H96
MOZ_REQ='anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and certificate leaf[subject.OU] = "43AQ936H96" and identifier "org.mozilla.firefox"'
RUNTIME_APP="$HOME/Library/Application Support/firefoxpwa/runtime/Firefox.app"
RUNTIME_DIR=$(dirname "$RUNTIME_APP")
ENGINE_APP="$HOME/Library/Application Support/Calendar Desk/Engine/Firefox.app"
APP_BIN="/Applications/Calendar Desk.app/Contents/MacOS/CalendarDesk"
NEED_TOOLS=1   # 1 only when Apple's tools, Homebrew or firefoxpwa are listed above
DL_PID=""; MON_PID=""; KEEP_PID=""; ENGINE_MNT=""; CLT_PLACEHOLDER=""
BREW_PKG="$HOME/Library/Caches/CalendarDesk/Homebrew.pkg"
BREW_PKG_URL='https://github.com/Homebrew/brew/releases/latest/download/Homebrew.pkg'
ADMIN_LOG='$HOME/.config/manly-calendar/CalendarDesk-admin.log'
ADMIN_RESULT='$HOME/.config/manly-calendar/CalendarDesk-admin.result'
PKG_ROUTE=0   # Homebrew's package (Apple silicon only) through macOS's password window, in the Welcome window
if { true >&3; } 2>/dev/null && [ "$(uname -m)" = arm64 ]; then PKG_ROUTE=1; fi

# Descriptor 3 carries the machine lines to the Welcome window. In Terminal it is closed: they are skipped.
if { true >&3; } 2>/dev/null; then FD3=1; else FD3=0; fi
emit() { if [ "$FD3" = 1 ]; then { printf '@@%s\n' "$*" >&3; } 2>/dev/null; fi; return 0; }

cleanup() {
  for p in $DL_PID $MON_PID $KEEP_PID ${PKG_PID:-}; do
    [ -n "$p" ] || continue
    pkill -P "$p" 2>/dev/null
    kill "$p" 2>/dev/null
  done
  # stopped half way: the Firefox disk image still attached, Apple's placeholder file still there
  [ -n "${ENGINE_MNT:-}" ] && { hdiutil detach -force "$ENGINE_MNT" -quiet >/dev/null 2>&1; rmdir "$ENGINE_MNT" 2>/dev/null; }
  [ -n "${CLT_PLACEHOLDER:-}" ] && sudo -n /bin/rm -f "$CLT_PLACEHOLDER" 2>/dev/null
  rm -f "$MARKER"
}

free_kb() { df -k "$HOME" 2>/dev/null | awk 'NR==2 {print $4}'; }
stop() {
  # a network step that failed for want of a network (or of room on the disk) says so, whatever it was
  case "$1" in brew|pwa)
    curl -fsI https://github.com --connect-timeout 10 >/dev/null 2>&1 || set -- network "No internet connection. Connect and try again." ;;
  runtime)
    if [ "$(free_kb)" -lt 1000000 ] 2>/dev/null; then set -- disk "Your Mac is out of space. Free some space and try again."
    elif ! curl -fsI "$MOZ_URL" --connect-timeout 10 >/dev/null 2>&1; then
      if curl -fsI https://captive.apple.com --connect-timeout 10 >/dev/null 2>&1; then set -- mozilla "Mozilla's download site did not answer. Try again later."
      else set -- network "No internet connection. Connect and try again."; fi
    fi ;;
  esac
  echo "$1" > "$FAILED"
  emit "fail $1"
  echo
  echo "$2"
  echo "In Calendar Desk, press Install to try again."
  echo
  echo "(For experts: bash \"$SETUP\")"
  exit 1
}
# pause_for N: the waits between tries, 5 s, then 15 s
pause_for() { case "$1" in 1) sleep 5 ;; *) sleep 15 ;; esac; }

# ---- the Firefox engine download: in the background, resumed after a drop, retried ----
engine_percent() {
  local size have
  size=$(cat "$SIZEFILE" 2>/dev/null); have=0
  [ -f "$DMG" ] && { echo 100; return; }
  [ -f "$PART" ] && have=$(stat -f %z "$PART" 2>/dev/null || echo 0)
  if [ -n "$size" ] && [ "$size" -gt 0 ] 2>/dev/null; then
    local p=$((have * 100 / size)); [ "$p" -gt 99 ] && p=99; echo "$p"
  else echo 0; fi
}
engine_download() {   # exit 0: the whole file is at $DMG
  mkdir -p "$CACHE" || return 1
  [ -f "$DMG" ] && return 0
  local url="" size="" have after code fails=0 n=0 delays="2 4 8 15 30" d
  # resolve the address once (so every resume asks for the same file); a different file than last time starts over
  while [ -z "$url" ] && [ "$n" -lt 6 ]; do
    url=$(curl -sIL -o /dev/null -w '%{url_effective}' --connect-timeout 15 --max-time 60 "$MOZ_URL" 2>/dev/null)
    case "$url" in https://*) ;; *) url=""; n=$((n + 1)); set -- $delays; shift $(( n > 4 ? 4 : n - 1 )); sleep "${1:-2}" ;; esac
  done
  [ -n "$url" ] || return 1
  if [ "$(cat "$PARTURL" 2>/dev/null)" != "$url" ]; then rm -f "$PART" "$SIZEFILE"; printf '%s' "$url" > "$PARTURL"; fi
  n=0
  while [ -z "$size" ] && [ "$n" -lt 6 ]; do
    size=$(curl -sIL --connect-timeout 15 --max-time 60 "$url" 2>/dev/null | tr -d '\r' | awk 'tolower($1)=="content-length:" {v=$2} END {print v}')
    case "$size" in ''|*[!0-9]*) size=""; n=$((n + 1)); sleep 2 ;; esac
  done
  [ -n "$size" ] || return 1
  printf '%s' "$size" > "$SIZEFILE"
  while :; do
    have=0; [ -f "$PART" ] && have=$(stat -f %z "$PART")
    [ "$have" -gt "$size" ] && { rm -f "$PART"; have=0; }
    if [ "$have" -eq "$size" ]; then mv -f "$PART" "$DMG"; rm -f "$PARTURL" "$SIZEFILE"; return 0; fi
    curl -fsSL -C - --connect-timeout 15 --speed-limit 2048 --speed-time 30 -o "$PART" "$url" 2>/dev/null
    code=$?
    after=0; [ -f "$PART" ] && after=$(stat -f %z "$PART")
    if [ "$code" -eq 33 ] || [ "$after" -gt "$size" ]; then rm -f "$PART"; after=0; fi   # the server refused the range: start over
    if [ "$after" -eq "$size" ]; then mv -f "$PART" "$DMG"; rm -f "$PARTURL" "$SIZEFILE"; return 0; fi
    if [ "$after" -gt "$have" ]; then fails=0; else fails=$((fails + 1)); fi
    [ "$fails" -ge 6 ] && return 1
    set -- $delays; shift $(( fails > 4 ? 4 : fails )); sleep "$1"
  done
}
engine_monitor() {   # reports the percent of the download once a second
  local last=-1 p
  while :; do
    p=$(engine_percent)
    [ "$p" != "$last" ] && { emit "percent runtime $p"; last=$p; }
    [ "$p" = 100 ] && return 0
    sleep 1
  done
}
start_engine_download() {
  engine_download & DL_PID=$!
  engine_monitor & MON_PID=$!
}
wait_engine_download() {   # in Terminal: a one-line text bar while the download goes on
  local shown=0
  while kill -0 "$DL_PID" 2>/dev/null; do
    if [ "$FD3" = 0 ]; then printf '\r  Downloading the Firefox engine… %s %%   ' "$(engine_percent)"; shown=1; fi
    sleep 1
  done
  [ "$shown" = 1 ] && printf '\n'
  wait "$DL_PID"; local rc=$?
  DL_PID=""
  [ -n "$MON_PID" ] && { kill "$MON_PID" 2>/dev/null; MON_PID=""; }
  return $rc
}
# Calendar Desk installs Mozilla's Firefox from the downloaded file (checked against Mozilla's signature) as its own engine, then
# firefoxpwa's engine is made as a clone of it: on the Mac's usual disk format (APFS) a clone shares the space of the first copy,
# so Firefox is on the disk once. 0 = done, 1 = not done (the caller falls back to the copy below).
engine_then_clone() {
  "$APP_BIN" --install-engine --from "$DMG" >/dev/null 2>&1 || return 1
  [ -d "$ENGINE_APP" ] || return 1
  mkdir -p "$RUNTIME_DIR" && find "$RUNTIME_DIR" -mindepth 1 -maxdepth 1 -exec rm -rf {} + || return 1
  if ! cp -cR "$ENGINE_APP" "$RUNTIME_DIR/Firefox.app.part" 2>/dev/null; then
    rm -rf "$RUNTIME_DIR/Firefox.app.part"
    ditto "$ENGINE_APP" "$RUNTIME_DIR/Firefox.app.part" || { rm -rf "$RUNTIME_DIR/Firefox.app.part"; return 1; }
  fi
  mv "$RUNTIME_DIR/Firefox.app.part" "$RUNTIME_APP" && [ -d "$RUNTIME_APP" ]
}
# The fallback: installs firefoxpwa's engine from the downloaded file the way `firefoxpwa runtime install` does: attach read-only,
# empty the runtime folder, copy Firefox.app, detach. 0 = done, 2 = the file is broken or not Mozilla's, 1 = anything else.
install_engine_from_file() {
  local mnt rc=1
  mnt=$(mktemp -d "${TMPDIR:-/tmp}/calendar-desk-firefox.XXXXXX") || return 1
  if hdiutil attach -readonly -nobrowse -noverify -noautoopen -mountpoint "$mnt" "$DMG" >/dev/null 2>&1; then
    ENGINE_MNT=$mnt
    if [ -d "$mnt/Firefox.app" ] && codesign --verify --deep --strict -R="$MOZ_REQ" "$mnt/Firefox.app" >/dev/null 2>&1 \
       && codesign -dv "$mnt/Firefox.app" 2>&1 | grep -q "^TeamIdentifier=$MOZ_TEAM\$"; then
      if mkdir -p "$RUNTIME_DIR" && find "$RUNTIME_DIR" -mindepth 1 -maxdepth 1 -exec rm -rf {} + \
         && ditto "$mnt/Firefox.app" "$RUNTIME_DIR/Firefox.app.part" && mv "$RUNTIME_DIR/Firefox.app.part" "$RUNTIME_APP" && [ -d "$RUNTIME_APP" ]; then rc=0
      else rm -rf "$RUNTIME_DIR/Firefox.app.part"; fi
    else rc=2; fi
    hdiutil detach "$mnt" -quiet >/dev/null 2>&1 || hdiutil detach -force "$mnt" -quiet >/dev/null 2>&1
    ENGINE_MNT=""
  else rc=2; fi
  rmdir "$mnt" 2>/dev/null
  return $rc
}
engine_from_download() {
  # the background download may have given up (offline for minutes while Apple's tools installed): one more resumable go
  wait_engine_download || { start_engine_download; wait_engine_download || return 1; }
  local rc=0
  engine_then_clone || { install_engine_from_file; rc=$?; }
  if [ "$rc" = 2 ]; then   # a broken file: delete it and download once more
    rm -f "$DMG"
    start_engine_download
    wait_engine_download || return 1
    rc=0; engine_then_clone || { install_engine_from_file; rc=$?; }
  fi
  [ "$rc" = 0 ] && rm -f "$DMG" "$PARTURL" "$SIZEFILE"
  return $rc
}
# Homebrew's signed installer package, for the administrator steps of the Welcome window: resumed after a drop, retried
brew_pkg_download() {
  [ -f "$BREW_PKG" ] && return 0
  mkdir -p "$CACHE" || return 1
  local url="" size="" have after fails=0 n=0
  while [ -z "$url" ] && [ "$n" -lt 6 ]; do
    url=$(curl -sIL -o /dev/null -w '%{url_effective}' --connect-timeout 15 --max-time 60 "$BREW_PKG_URL" 2>/dev/null)
    case "$url" in https://*) ;; *) url=""; n=$((n + 1)); sleep 3 ;; esac
  done
  [ -n "$url" ] || return 1
  size=$(curl -sIL --connect-timeout 15 --max-time 60 "$url" 2>/dev/null | tr -d '\r' | awk 'tolower($1)=="content-length:" {v=$2} END {print v}')
  case "$size" in ''|*[!0-9]*) return 1 ;; esac
  printf '%s' "$size" > "$BREW_PKG.size"
  while :; do
    have=0; [ -f "$BREW_PKG.part" ] && have=$(stat -f %z "$BREW_PKG.part")
    [ "$have" -gt "$size" ] && { rm -f "$BREW_PKG.part"; have=0; }
    [ "$have" -eq "$size" ] && { mv -f "$BREW_PKG.part" "$BREW_PKG"; rm -f "$BREW_PKG.size"; return 0; }
    curl -fsSL -C - --connect-timeout 15 --speed-limit 2048 --speed-time 30 -o "$BREW_PKG.part" "$url" 2>/dev/null
    after=0; [ -f "$BREW_PKG.part" ] && after=$(stat -f %z "$BREW_PKG.part")
    if [ "$after" -gt "$have" ]; then fails=0; else fails=$((fails + 1)); fi
    [ "$fails" -ge 6 ] && return 1
    sleep $(( fails > 3 ? 15 : 3 ))
  done
}
# Asks the window for macOS's own password window; shows what the administrator steps print, waits for their result.
admin_steps() {
  rm -f "$ADMIN_RESULT" "$ADMIN_LOG"; : > "$ADMIN_LOG"
  echo "macOS asks for your Mac password in its own window. Calendar Desk never sees it."
  emit "admin"
  local shown=0 total line
  while :; do
    total=$(wc -l < "$ADMIN_LOG" 2>/dev/null | tr -d ' '); total=${total:-0}
    if [ "$total" -gt "$shown" ]; then
      sed -n "$((shown + 1)),${total}p" "$ADMIN_LOG" | while IFS= read -r line; do
        case "$line" in @@*) emit "${line#@@}" ;; *) printf '%s\n' "$line" ;; esac
      done
      shown=$total
    fi
    [ -f "$ADMIN_RESULT" ] && break
    # Homebrew's package still downloading: its percent goes to the Homebrew line of the window
    if [ -f "$BREW_PKG.part" ] && [ -s "$BREW_PKG.size" ]; then
      emit "percent brew $(( $(stat -f %z "$BREW_PKG.part" 2>/dev/null || echo 0) * 99 / $(cat "$BREW_PKG.size") ))"
    fi
    sleep 1
  done
  case "$(cat "$ADMIN_RESULT")" in
    cancelled) stop admin-cancelled "You did not allow it in the macOS window." ;;
    failed) stop admin "macOS did not run the administrator steps." ;;
  esac
  return 0
}
engine_with_firefoxpwa() {   # the old way, up to 3 tries
  local n=1
  while [ "$n" -le 3 ]; do
    firefoxpwa runtime install && [ -d "$RUNTIME_APP" ] && return 0
    [ "$n" -lt 3 ] && pause_for "$n"
    n=$((n + 1))
  done
  return 1
}

echo 'Setting up Calendar Desk. This takes a while. You can leave it running.'
echo

if [ "$NEED_TOOLS" = 1 ]; then
  id -Gn | grep -qw admin || stop admin "This needs a Mac administrator account."
  curl -fsI https://github.com --connect-timeout 15 >/dev/null || stop network "No internet connection. Connect and try again."
elif [ ! -d "$RUNTIME_APP" ]; then
  [ "$(free_kb)" -lt 1000000 ] 2>/dev/null && stop disk "Your Mac is out of space. Free some space and try again."
  curl -fsI "$MOZ_URL" --connect-timeout 15 >/dev/null 2>&1 || stop runtime "The Firefox engine did not download."
fi

# what was there before this run (the administrator steps may install Apple's tools and Homebrew before their own steps)
CLT_AT_START=0; xcode-select -p >/dev/null 2>&1 && CLT_AT_START=1
BREW_AT_START=0; command -v brew >/dev/null 2>&1 && BREW_AT_START=1

# The Firefox engine downloads in the background while the other steps run.
[ -d "$RUNTIME_APP" ] || start_engine_download

# Apple's tools, Homebrew and firefoxpwa: only for a build of Calendar Desk without its own firefoxpwa (NEED_TOOLS=1)
if [ "$NEED_TOOLS" = 1 ]; then
# Apple's tools and Homebrew need an administrator. In the Welcome window: macOS's own password window, once (the app asks
# for it); Homebrew's installer package is downloaded first. In Terminal: the password, once, for sudo, kept alive.
if ! xcode-select -p >/dev/null 2>&1 || ! command -v brew >/dev/null 2>&1; then
  if [ "$FD3" = 1 ]; then
    if [ "$PKG_ROUTE" = 1 ] && ! command -v brew >/dev/null 2>&1; then
      # Homebrew's package downloads while Apple's tools install; the administrator steps wait for it
      rm -f "$BREW_PKG.failed"; ( brew_pkg_download || : > "$BREW_PKG.failed" ) & PKG_PID=$!
    fi
    admin_steps
  fi
  # Terminal, or an Intel Mac (Homebrew's package is for Apple silicon): Homebrew's install.sh needs sudo
  if [ "$FD3" = 0 ] || { [ "$PKG_ROUTE" = 0 ] && ! command -v brew >/dev/null 2>&1; }; then
    echo "Type your Mac password and press Return. Nothing shows while you type; that is normal."
    sudo -v || stop admin "This needs a Mac administrator account and its password."
    ( while :; do sleep 50; sudo -n -v 2>/dev/null || exit 0; done ) & KEEP_PID=$!
  fi
fi

emit "step clt"; echo clt > "$STEP"
if xcode-select -p >/dev/null 2>&1; then
  if [ "$CLT_AT_START" = 1 ]; then
    echo 'Apple Developer Tools: already installed. Skipping.'
  else
    echo 'Apple Developer Tools: installed.'
  fi
else
  echo 'Step 1 of 4: Apple Developer Tools (Apple'\''s command line tools).'
  # Homebrew's own route (softwareupdate), without Apple's window (in the Welcome window the administrator steps did it)
  if [ "$FD3" = 0 ]; then
    CLT_PLACEHOLDER=/tmp/.com.apple.dt.CommandLineTools.installondemand.in-progress
    sudo -n /usr/bin/touch "$CLT_PLACEHOLDER" 2>/dev/null
    CLT_LABEL=$(/usr/sbin/softwareupdate -l 2>&1 | grep -B 1 -E 'Command Line Tools' | awk -F'*' '/^ *\*/ {print $2}' | sed -e 's/^ *Label: //' -e 's/^ *//' | sort -V | tail -n1)
    if [ -n "$CLT_LABEL" ]; then
      echo "Installing $CLT_LABEL"
      sudo -n /usr/sbin/softwareupdate -i --verbose "$CLT_LABEL"
      sudo -n /usr/bin/xcode-select --switch /Library/Developer/CommandLineTools 2>/dev/null
    fi
    sudo -n /bin/rm -f "$CLT_PLACEHOLDER" 2>/dev/null; CLT_PLACEHOLDER=""
  fi
  if ! xcode-select -p >/dev/null 2>&1; then
    echo clt-window > "$STEP"   # the window and the Terminal fallback say "Apple's installer" only now
    echo "macOS opens its own installer window: click Install (not Get Xcode) and wait."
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
fi
emit "done clt"

emit "step brew"; echo brew > "$STEP"
if command -v brew >/dev/null 2>&1; then
  if [ "$BREW_AT_START" = 1 ]; then
    echo 'Homebrew: already installed. Skipping.'
  else
    echo 'Homebrew: installed.'
  fi
else
  echo 'Step 2 of 4: installing Homebrew with Homebrew'\''s own installer.'
  if [ "$PKG_ROUTE" = 1 ]; then
    # Apple's tools came from Apple's window after the administrator steps: Homebrew's package needs one more OK
    [ -n "${PKG_PID:-}" ] && { wait "$PKG_PID"; PKG_PID=""; }
    [ -f "$BREW_PKG" ] || brew_pkg_download || stop brew "Homebrew's installer did not download."
    admin_steps
    for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$b" ] && eval "$("$b" shellenv)"; done
    command -v brew >/dev/null 2>&1 || stop brew "Homebrew did not install."
  fi
fi
if ! command -v brew >/dev/null 2>&1; then
  BREW_INSTALLER=$(mktemp "${TMPDIR:-/tmp}/calendar-desk-brew.XXXXXX") || stop brew "Homebrew did not install."
  curl -fsSL --retry 5 --retry-all-errors --connect-timeout 15 -o "$BREW_INSTALLER" https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh \
    || { rm -f "$BREW_INSTALLER"; stop brew "Homebrew did not install."; }
  NONINTERACTIVE=1 /bin/bash "$BREW_INSTALLER" || { rm -f "$BREW_INSTALLER"; stop brew "Homebrew did not install."; }
  rm -f "$BREW_INSTALLER"
  if ! command -v brew >/dev/null 2>&1; then
    for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$b" ] && eval "$("$b" shellenv)"; done
  fi
  command -v brew >/dev/null 2>&1 || stop brew "Homebrew did not install."
  export HOMEBREW_NO_AUTO_UPDATE=1   # Homebrew was just installed: it is up to date
  echo 'Calendar Desk does not need the "Next steps" or the note above. You can ignore them.'
fi
rm -f "$BREW_PKG" "$BREW_PKG.part" "$BREW_PKG.size" "$BREW_PKG.failed"
emit "done brew"

emit "step firefoxpwa"; echo firefoxpwa > "$STEP"
if command -v firefoxpwa >/dev/null 2>&1; then
  echo 'Firefox PWA: already installed. Skipping.'
else
  echo 'Step 3 of 4: installing Firefox PWA with Homebrew.'
  n=1
  until brew install firefoxpwa; do
    [ "$n" -ge 3 ] && stop pwa "Firefox PWA did not install."
    pause_for "$n"; n=$((n + 1))
  done
  echo 'Calendar Desk does not need the "Next steps" or the note above. You can ignore them.'
fi
emit "done firefoxpwa"
fi   # NEED_TOOLS

emit "step runtime"; echo runtime > "$STEP"
if [ -d "$RUNTIME_APP" ]; then
  echo 'Firefox engine: already installed. Skipping.'
else
  echo 'Step 4 of 4: downloading the Firefox engine from Mozilla.'
  [ -n "$DL_PID" ] || start_engine_download
  engine_from_download || engine_with_firefoxpwa || stop runtime "The Firefox engine did not download."
fi
[ -d "$RUNTIME_APP" ] || stop runtime "The Firefox engine did not download."
emit "percent runtime 100"
emit "done runtime"

echo
echo "All set. Returning to Calendar Desk…"
open -b com.manlybeachlabs.calendar
```

You can read it, run it yourself (`bash "$HOME/.config/manly-calendar/Calendar Desk Setup.command"`) or, for a build without its own firefoxpwa, install the same things by hand: `brew install firefoxpwa` and `firefoxpwa runtime install`.

## Check your download (optional)

Each release has a `CalendarDesk-<version>.dmg.sha256` file next to the DMG. Put both in the same folder and run:

```bash
shasum -a 256 -c CalendarDesk-<version>.dmg.sha256
```

It should print `CalendarDesk-<version>.dmg: OK`. This proves the file is the one that was published. The source code is in this repo, and you can build the app yourself: see [For developers](../README.md#for-developers).

## Settings & More

Choose **Settings & More…** in the Calendar Desk menu (`⌘,`). One page, no tabs:

- **Open at login** (off by default) and **Live updates** (on by default; help line: "Your next meetings in the menu bar. Off: no meetings in the menu.").
- **Check for updates automatically** (on by default): once a day Calendar Desk looks for a newer version (see [Update](#update)).
- **Set Up Calendar Desk…**.
- **Made by Manly Beach Labs** ("More free apps for your Mac."): Website, Follow on X and GitHub.
- At the top: the icon, the name, the version, a **What's new** link and a small **Check for Updates…** button under the version. This page is also what the About item of the Calendar window's app menu opens.

**Check for Updates…** is also in the application menu of the Calendar window, right under the About item. The menu itself has **Refresh Now**, **Open Calendar Desk**, **Check for Updates…**, **Settings & More…**, then **Visit Manly Beach Labs**, **Follow Manly Beach Labs on X** and **View Calendar Desk on GitHub**, and **Quit Calendar Desk**.

## Start at login

Calendar Desk does not start at login by default, and nothing switches it on for you. To turn it on, choose **Settings & More…** in the Calendar Desk menu and switch on **Open at login**. One switch starts both parts: the menu bar item and the Calendar window (the window starts hidden, not in front). Do not use the Dock's Options > Open at Login as well: that adds a second login item with the same name. If macOS needs your OK, the box stays off and Calendar Desk shows "macOS needs your OK" with an **Open Login Items** button; the pane is **System Settings > General > Login Items & Extensions** (**Login Items** on macOS 13 and 14).

## Update

From 0.2.1 on, Calendar Desk updates itself, and only when you say so. Once a day, in the background, it looks for a newer version (with [Sparkle](https://sparkle-project.org), the updater many Mac apps use). When there is one, a window shows the new version and what is new in it, with **Install Update**, **Remind Me Later** and **Skip This Version**. Nothing is downloaded or installed before you press **Install Update**; then Calendar Desk downloads the new version, checks its signature, replaces itself and opens again. Your settings, your Google sign-in and the Calendar window stay as they are. **Check for Updates…** in the menu bar menu or in Settings & More looks at once.

Every update is signed with Calendar Desk's own update key, and so is the list of versions it reads: an update or a list that was changed or signed with another key is refused, and the version you have keeps running. Switch **Check for updates automatically** off in Settings & More to stop the daily check; nothing is sent then (what the check sends: [privacy](privacy.md#what-calendar-desk-sends-and-to-whom)).

To update from a disk image (DMG) instead, quit Calendar Desk first (**Quit Calendar Desk** in its menu bar menu): while it runs, Finder refuses to replace it because it is in use. **Install Update** quits and reopens it by itself.

Version 0.2.0 and earlier cannot update themselves: download the new DMG from the [releases page](https://github.com/manlybeachlabs/calendar-desk/releases) and drag **Calendar Desk** onto **Applications** again (choose **Replace**). Your settings stay. What 0.2.1 does with a 0.2.0 install: [Updating from 0.2.0](#updating-from-020).

## Uninstall

There is no uninstall button; you remove Calendar Desk by hand. Four steps, in this order:

1. **Switch off Open at login** (only if you switched it on): in **Settings & More…** untick **Open at login**. If you skip this, remove the entry yourself in **System Settings > General > Login Items & Extensions** (**Login Items** on macOS 13 and 14).
2. **Quit** with **Quit Calendar Desk** in the menu bar menu. This also closes the Calendar window.
3. **Move the app to the Trash:** in Finder, open **Applications** and drag **Calendar Desk** to the Trash. This is not enough on its own: step 4 removes the second "Calendar Desk" that stays behind.
4. **Remove the Calendar Desk window.** (Also delete the folder `~/Library/Application Support/Calendar Desk`: it holds Firefox, about 530 MB.) It is a separate small app that Firefox PWA made: its own app in the Applications folder of your home folder, also named **Calendar Desk** (an early build may have named it **Calendar**). Without Terminal: in Finder choose **Go > Home**, open **Applications** and drag **Calendar Desk** to the Trash. The clean way is firefoxpwa's own command, in Terminal. Run it before step 3, because the program is inside the app:

   ```bash
   export FFPWA_SYSDATA="/Applications/Calendar Desk.app/Contents/Resources/firefoxpwa"
   export FFPWA_EXECUTABLES="/Applications/Calendar Desk.app/Contents/Helpers"
   "$FFPWA_EXECUTABLES/firefoxpwa" site list
   "$FFPWA_EXECUTABLES/firefoxpwa" site uninstall <id>
   ```

   `site list` prints each web app with its id; use the id of the site named **Calendar Desk** (its address is calendar.google.com; an early build may show Google Calendar or Calendar). This removes the window app and its profile, which holds your Google sign-in in that window. If **Calendar Desk** is still in that folder afterwards, drag it to the Trash. If the command is not found (the app is already in the Trash), drag **Calendar Desk** from the Applications folder of your home folder to the Trash instead, and delete the folder `~/Library/Application Support/firefoxpwa` if you do not use Firefox PWA for anything else (it holds the window's profile, with your Google sign-in in it).

Optional:

- **Your Calendar Desk settings** (your Live updates choice, the saved web key, the log and the install script): `rm -r "$HOME/.config/manly-calendar"`. An early build's folder is separate and Calendar Desk never touches it; see [troubleshooting](troubleshooting.md).
- **Tools from 0.2.0** (Homebrew, Homebrew's firefoxpwa, Apple's tools) are kept unless you remove them, because other apps may use them. See [Updating from 0.2.0](#updating-from-020).

Your Google account and calendars are not changed by any of this.
