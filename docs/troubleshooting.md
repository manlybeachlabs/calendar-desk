# Troubleshooting

## Where is the Calendar Desk app?

Calendar Desk is two programs that work as one app. Open **Calendar Desk** from Applications, Launchpad or Spotlight: the Calendar window opens, its icon (today's date) is in the Dock, and the menu bar item shows the next meeting. If only the menu bar item is there, open Calendar Desk again (or choose **Open Calendar Desk** in its menu). Quit asks the whole app to quit: ⌘Q in the Calendar window also quits the menu bar item, and **Quit Calendar Desk** in the menu bar menu also closes the Calendar window. Spotlight lists two "Calendar Desk" apps (the Calendar window and the menu bar program); either one opens the same app.

## Where are Calendar Desk's settings?

Any of these opens **Settings & More**:

- Click the Calendar Desk item in the menu bar, then **Settings & More…** (⌘,).
- In the Calendar window: the menu named after the app (next to the Apple menu), then **Settings & More…** (⌘,). The same item is first in the Dock menu of the Calendar Desk window (right-click its Dock icon).
- Open **Calendar Desk** again from Applications or Launchpad while it is running.

If Calendar Desk is not running, the first two start it and open the settings. The settings of the browser that runs the Calendar Desk window are in the Calendar window's **Tools** menu, named **Advanced Browser Settings…**; you should rarely need them.

## I cannot see Calendar Desk in the menu bar

macOS hides menu bar items that do not fit. If your menu bar is crowded (a notch makes this common), Calendar Desk can sit behind the **«** chevron or not show at all.

- Hold **⌘** and drag icons you do not need out of the menu bar to make room. Menu bar manager apps can also hide icons for you.
- When nothing is left today, Calendar Desk shows only a small icon (an umbrella from 05:00 to 18:59, a moon otherwise), which takes very little room.

## The menu says "Not connected"

Calendar Desk has no calendar to read yet.

- Choose **Settings & More…** in the Calendar Desk menu, then **Set Up Calendar Desk…**. The welcome window shows the next step: **Install** (if Firefox is missing) or **Sign In to Google…**. Until set-up is finished the menu bar says "Set up", and the menu starts with **Set Up Calendar Desk…**.
- If the menu says "Live updates are off.", choose **Turn On Live Updates** right under it (or switch **Live updates** back on in Settings & More).

## The install did not finish

- The setup runs inside the welcome window. If it stopped, the window says why and the button is **Install** again: press it, and steps that are already done are skipped. A half-downloaded Firefox continues where it stopped.
- If the script stops, it prints one line saying what failed and "press Install in Calendar Desk to try again." in the console; the whole output is saved in `Calendar Desk Setup.log` in the settings folder (`~/.config/manly-calendar/`).
- If the script ended and something is still missing, the welcome window says why: "No internet connection. Connect and try again." (check your connection), "Mozilla's download site did not answer. Try again later." (Mozilla's site, not your Mac; wait a while), "Your Mac is out of space. Free some space and try again." (the setup needs about 2 GB free; the window waits by itself while there is less) or "The Firefox engine did not download. Try again." Press **Install** again; the download continues where it stopped. Calendar Desk checks the download against Mozilla's signature and deletes anything that does not match, so a file that is not Mozilla's is never used.
- **Stopped on purpose:** **Cancel** stops the setup and the window says "The setup was stopped. Press Install to start again."
- **Prefer Terminal?** **Open in Terminal instead** (in the installing stage) runs the same script in a Terminal window.
- **"Your Mac is almost out of space."** The welcome window shows this when the Mac is very low on free disk space. Press **Open Storage Settings…**, free some space (empty the Trash, remove large files); the window carries on by itself.
- No internet or a firewall that blocks Mozilla's download servers (`download.mozilla.org`, `download-installer.cdn.mozilla.net`) stops the install. Try another network. No Mac password and no administrator account is needed.
- You can read the script before you run it: [install.md](install.md#what-the-install-script-does).

## "Signed out of Google" or "Not connected"

Live mode reads the sign-in of the Calendar Desk window. When Google signs you out there, Calendar Desk cannot read your calendar.

1. Choose **Settings & More…**, then **Set Up Calendar Desk…** and **Sign In to Google…** (or **Open Calendar Desk** in the menu, then sign in).
2. Choose **Refresh Now** in the Calendar Desk menu.

## The menu bar and Dock name of the Calendar window says "Firefox"

With the passkey engine the Calendar window runs on Mozilla's own, untouched Firefox, and macOS takes the bold app name in the menu bar, the Dock label and Cmd-Tab from that program, which cannot be renamed without breaking Mozilla's signature (and with it passkeys). The window, the Dock icon with today's date, its menu items and Quit still say Calendar Desk.

To see where the engine stands, run in Terminal: `"/Applications/Calendar Desk.app/Contents/MacOS/CalendarDesk" --engine-status`. It prints the engine's place and version, whether its signature checks out, and whether the window starts on it ("route: engine") or the way it did before ("route: firefoxpwa") with the reason. `engine.log` in `~/.config/manly-calendar` has one line per install or failure.

If the engine ended before a window showed, Calendar Desk remembers it (an `engine-failed` file next to the engine), opens the window through firefoxpwa as before and tries the engine again only after a newer Firefox arrives or you run **Set Up Calendar Desk** again. Passkeys then fall back to the way out below.

## Google asks for a passkey and only "Touch your security key" appears

This means signing in with Touch ID or your phone does not work in the Calendar window yet. Usually it is still being set up
after an update: the Calendar Desk menu then shows **Touch ID sign-in: downloading…**, and when it is ready Calendar Desk
asks "Turn on Touch ID sign-in?". Click **Restart Now**: the Calendar window closes and opens again in a few seconds, and
nothing is lost. If you clicked **Not Now**, choose **Turn On Touch ID Sign-In…** in the Calendar Desk menu later.

The first time you use it, macOS asks "Allow Firefox to access your accounts with saved passkeys?": click **Allow**. (The
Calendar window runs on Mozilla's Firefox; that is why macOS names it.)

To sign in right now anyway:

1. Click **Cancel** in the "Touch your security key" box. (The box says this too.)
2. On Google's page, click **Try another way**.
3. Choose your password, or **Tap Yes on your phone or tablet**.

A USB security key still works: touch it when the box asks.

Why it happens: macOS lets a browser use Touch ID and phone sign-in only when the browser carries a permission Apple gives to
each browser maker. Firefox PWA changes and re-signs its Firefox, so the permission is gone; Calendar Desk therefore downloads
Mozilla's own, untouched Firefox (the passkey engine) and moves the Calendar window onto it.

## Calendar Desk says live mode is paused

Live mode is unofficial. If Google refuses three requests in a row (HTTP 401, 403 or 429), Calendar Desk pauses live mode for an hour so it does not keep knocking, and says so in one line in the menu. Nothing is wrong with your Mac. Try again after the hour, or sign in again in the Calendar Desk window. If it keeps happening, Google may have changed or blocked the endpoint: check the [releases page](https://github.com/manlybeachlabs/calendar-desk/releases) and open an [issue](https://github.com/manlybeachlabs/calendar-desk/issues).

## Calendar Desk says Google changed something

Calendar Desk uses Google's web endpoint, not the official Calendar API. It is unofficial and Google can change it without notice. Check the releases page for an update, and open an issue if there is none yet.

## The Join button does nothing

- With the Calendar Desk window set up, Google Meet calls and Google documents open in its window (as a new tab). Zoom, Teams, Webex, Whereby calls and pages on other sites open in your default browser. Use **Settings & More…**, then **Set Up Calendar Desk…**, if you have not done that yet.
- With no Calendar Desk window (not set up, or Firefox missing), every click opens your default browser: Join, documents, the event page and **Open Calendar Desk**.
- If Calendar Desk is running but its Calendar window is closed, Calendar Desk restarts it. If you only minimised its window or moved it to another desktop, Calendar Desk brings that window back and does not restart anything. Give it a few seconds.
- The call may not be a Meet, Zoom, Teams, Webex or Whereby link. Other links are listed as normal links under the event.
- If your browser or the meeting app asks for permission, allow it once.

## The Calendar window is gone

Closing the last Calendar window can leave Calendar Desk running without one. Click **Open Calendar Desk** in the Calendar Desk menu: Calendar Desk restarts the app and a window opens. If that does not help, quit the app from the Dock and try again.

## The Calendar window says "Firefox is running using Rosetta"

On a Mac with Apple silicon, the Calendar window ran through Rosetta, Apple's translator for Intel apps: slower, and harder on the battery. Calendar Desk 0.3.0 and earlier could start it that way when Calendar Desk itself was opened through Rosetta (installed from a Terminal set to **Open using Rosetta**, or with that box ticked in Calendar Desk's **Get Info**), or when the window came from a firefoxpwa built for Intel Macs (an Intel Homebrew in `/usr/local`, kept from an older Mac, as 0.2.0 used it). Update Calendar Desk, then quit the Calendar window (⌘Q) and open it again: it now always runs natively. Activity Monitor's **Kind** column says **Apple** for it.

## ⌘Q in the Calendar Desk window asks a question from Firefox

Calendar Desk sets Firefox so that ⌘Q quits without asking. If Firefox asks whether to quit, update Calendar Desk.

## Events are missing or late

- Calendar Desk shows today and tomorrow, and hides events you declined and cancelled events.
- Calendars you switched off in Google Calendar are not shown.
- Live mode asks Google at most every 5 minutes. **Refresh Now** reloads sooner.

## macOS will not open Calendar Desk

Calendar Desk 0.2.0 and later are notarized by Apple: macOS only asks once whether to open an app downloaded from the internet. If macOS blocks it instead (an older build that is not notarized, or a copy you built yourself), approve it in System Settings:

1. Double-click **Calendar Desk** and click **Done** (not Move to Trash).
2. Open **System Settings > Privacy & Security**, scroll to **Security**, and click **Open Anyway** next to "Calendar Desk was blocked".
3. Enter your Mac password (an administrator account; a standard user needs an administrator). Open Calendar Desk again.

On macOS 13 and 14, Control-click the app and choose **Open** instead. More in [First time you open it](install.md#first-time-you-open-it-macos-warnings).

## Open at login does not stay on

**Open at login** is off by default and Calendar Desk never switches it on by itself. Switch it on in **Settings & More…** and read the message Calendar Desk shows if macOS refuses. You can check and change it in **System Settings > General > Login Items**.

## I want to remove the tools Calendar Desk installed

Calendar Desk carries firefoxpwa itself and downloads only Firefox, so there is nothing else to remove: see [Requirements and how to remove them](install.md#requirements-and-how-to-remove-them).

## I had 0.2.0 and Homebrew, Apple's tools or firefoxpwa are still on my Mac

That is expected. Updating to 0.2.1 keeps your Firefox profile and your Google sign-in, reinstalls nothing and removes nothing of Homebrew's. Calendar Desk uses its own firefoxpwa from then on. After you have opened Calendar Desk 0.2.1 once, you can remove Homebrew's firefoxpwa (`brew uninstall firefoxpwa`), Homebrew and Apple's tools yourself if nothing else on your Mac needs them: [Updating from 0.2.0](install.md#updating-from-020).

## I used the early NextCal build

Calendar Desk copies your settings once from the early build's folder `~/.config/nextcal` into `~/.config/manly-calendar` and never changes or deletes the early folder and deleting `~/.config/manly-calendar` does not touch it either. The early build may still be installed, so it is yours to remove: quit it, drag NextCal.app to the Trash, switch it off in System Settings, General, Login Items, and delete that folder by hand if you want it gone. If you deleted `~/.config/manly-calendar` and the early folder still exists, opening Calendar Desk again copies the early settings again. To avoid it, remove the early folder by hand first.

## Report a problem

Choose **Report a Problem…** in the Calendar Desk menu (next to **Settings & More…**), or on the warning row of the Welcome window when something failed. On Windows and Linux the same item is in the tray menu and in Settings. If Calendar Desk quit unexpectedly, the next start asks once whether to send a report (**Not Now** or **Review Report…**).

The report window says at the top: "Nothing is sent until you press Send. Private details are removed from every file below." Then:

- **What we noticed**: the problems Calendar Desk found (a setup step that failed, that it quit unexpectedly last time, that it runs translated, low disk space, a missing browser engine). Answer **Yes**, **No** or **Not sure** for each.
- **What happened?**: an optional note, and your email address if you would like an answer (it is only used to answer).
- **Files we'll send**: `about.txt`, `setup.log` (each command of the last setup and its result) and `app.log` (the last 200 lines of the log), each with its size and what was removed ("removed: 2 emails, 1 path"). **View** shows the file exactly as it will be sent; untick it to leave it out.

Press **Send Report**: the window says "Sent. Report number …" (keep it if you want the report deleted later; reports are kept 90 days). If it cannot be sent (no internet, or the service is busy), the window says so and keeps everything: press **Try Again**, or use **Open GitHub Issue…**, which copies the report and opens a new issue on GitHub for you to paste it into, or **Copy** and send it any other way. Windows and Linux have the same window. See [privacy](privacy.md#what-calendar-desk-sends-and-to-whom).

## Send feedback

Choose **Send Feedback…** (under **Report a Problem…**). **Open a GitHub issue (recommended)** opens a new issue with the version and your system filled in; **Send a message** opens the same window with only your message, an optional email address and the basic facts (the log files are unticked; tick them if they help).

## Couldn't open the Calendar Desk window

After **Sign In to Google…** the Welcome window can say it could not set up the Calendar Desk window. The line says which step failed:

- "Couldn't set up the Calendar Desk window's profile." or "Couldn't install the Calendar Desk window." The Calendar window's program (firefoxpwa) stopped with an error.
- "Couldn't save the Calendar Desk window's settings." A file in Calendar Desk's folder could not be written. Check that the disk is not full.
- "The Calendar Desk window couldn't start for the first time." The browser engine did not start.
- "Couldn't download the browser engine for the Calendar Desk window. Check your internet connection."

What to try, in this order:

1. Click **Try Again**. Quit Calendar Desk (menu, **Quit Calendar Desk**), open it again, and click **Sign In to Google…**.
2. Free some disk space (the Calendar window needs about 2 GB free to set up).
3. Calendar Desk should not run translated. On a Mac with Apple silicon, select Calendar Desk in Finder, choose **File**, **Get Info**, and untick **Open using Rosetta** if it is there. See also [the Rosetta note above](#the-calendar-window-says-firefox-is-running-using-rosetta).
4. Click **Report a Problem…** (next to **Try Again**), check what it noticed and the files, and send it or open a GitHub issue. `setup.log` in the report shows each command of the setup, its exit status and its last output lines.

