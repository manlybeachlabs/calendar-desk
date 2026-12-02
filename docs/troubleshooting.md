# Troubleshooting

## Where is the Calendar Desk app?

Calendar Desk is two programs that work as one app. Open **Calendar Desk** from Applications, Launchpad or Spotlight: the Calendar window opens, its icon (today's date) is in the Dock, and the menu bar item shows the next meeting. If only the menu bar item is there, open Calendar Desk again (or choose **Open Calendar Desk** in its menu). Quit asks the whole app to quit: ⌘Q in the Calendar window also quits the menu bar item, and **Quit Calendar Desk** in the menu bar menu also closes the Calendar window. Spotlight lists two "Calendar Desk" apps (the Calendar window and the menu bar program); either one opens the same app.

## Where are Calendar Desk's settings?

Any of these opens **Settings & More**:

- Click the Calendar Desk item in the menu bar, then **Settings & More…** (⌘,).
- In the Calendar window: the menu named after the app (next to the Apple menu), then **Calendar Desk Settings…** (⌘,). The same item is first in the Dock menu of the Calendar Desk window (right-click its Dock icon).
- Open **Calendar Desk** again from Applications or Launchpad while it is running.

If Calendar Desk is not running, the first two start it and open the settings. The settings of the browser that runs the Calendar Desk window are in the Calendar window's **Tools** menu, named **Browser Settings (advanced)…**; you should rarely need them.

## I cannot see Calendar Desk in the menu bar

macOS hides menu bar items that do not fit. If your menu bar is crowded (a notch makes this common), Calendar Desk can sit behind the **«** chevron or not show at all.

- Hold **⌘** and drag icons you do not need out of the menu bar to make room. Menu bar manager apps can also hide icons for you.
- When nothing is left today, Calendar Desk shows only a small icon (an umbrella from 05:00 to 18:59, a moon otherwise), which takes very little room.

## The menu says "Not connected"

Calendar Desk has no calendar to read yet.

- Choose **Settings & More…** in the Calendar Desk menu, then **Set up Google Calendar…**. The welcome window shows the next step: **Install in Terminal** (if tools are missing) or **Sign In to Google…**. Until set-up is finished the menu bar says "Set up" and the menu starts with **Set Up Calendar Desk…**.
- Or choose **Use a private calendar address…** on the same page (no install, no sign-in). Google only shows the address in **Settings > your calendar > Integrate calendar > Secret address in iCal format**. If you reset the address in Google, copy the new one and choose the button again.
- If the menu says "Live updates are off. Add an address.", switch **Live updates (unofficial)** back on in Settings & More, or add a private address.

## The install in Terminal did not finish

- The button in the welcome window is available again if you close the Terminal window early. Press **Install in Terminal** again: steps that are already done are skipped.
- If the script stops, it prints one line saying what failed and the command to try again. Close that window and press the button again.
- If the script ended and something is still missing, the welcome window says **That did not finish. Press Install in Terminal to try again.** Press the button again.
- **Command Line Tools:** macOS opens its own installer window. Click **Install** there and wait; the script continues when it is done. This download can take a while. The window can open behind Terminal: Calendar Desk's script asks it to come forward; if you still do not see it, click its icon in the Dock.
- **"Your Mac is almost out of space."** The welcome window shows this when the Mac is very low on free disk space. Press **Open Storage Settings…**, free some space (empty the Trash, remove large files); the window carries on by itself.
- **Homebrew** asks for your Mac password in Terminal (nothing shows while you type; that is normal). You need an administrator account.
- No internet or a firewall that blocks `raw.githubusercontent.com`, GitHub or Mozilla's download servers stops the install. Try another network.
- You can read the script before you run it: [install.md](install.md#what-the-install-script-does).

## "Signed out of Google" or "Not connected"

Live mode reads the sign-in of the Calendar Desk window. When Google signs you out there, Calendar Desk cannot read your calendar.

1. Choose **Settings & More…**, then **Set up Google Calendar…** and **Sign In to Google…** (or **Open Calendar Desk** in the menu, then sign in).
2. Choose **Refresh Now** in the Calendar Desk menu.

Until then Calendar Desk uses your private calendar address if you set one, which can be a few hours behind.

## Calendar Desk says live mode is paused

Live mode is unofficial. If Google refuses three requests in a row (HTTP 401, 403 or 429), Calendar Desk pauses live mode for an hour so it does not keep knocking, uses your private calendar address if you set one, and says so in one line in the menu. Nothing is wrong with your Mac. Try again after the hour, sign in again in the Calendar Desk window, or use the private address. If it keeps happening, Google may have changed or blocked the endpoint: check the [releases page](https://github.com/manlybeachlabs/manly-calendar/releases) and open an [issue](https://github.com/manlybeachlabs/manly-calendar/issues).

## Calendar Desk says Google changed something

Calendar Desk uses Google's web endpoint, not the official Calendar API. It is unofficial and Google can change it without notice. Calendar Desk then falls back to your private calendar address. Check the releases page for an update, and open an issue if there is none yet.

## The Join button does nothing

- With the Calendar Desk window set up, Google Meet calls and Google documents open in its window (as a new tab). Zoom, Teams, Webex, Whereby calls and pages on other sites open in your default browser. Use **Settings & More…**, then **Set up Google Calendar…**, if you have not done that yet.
- With no Calendar Desk window (not set up, or Firefox PWA missing), every click opens your default browser: Join, documents, the event page and **Open Calendar Desk**.
- If Calendar Desk is running but its Calendar window is closed, Calendar Desk restarts it. If you only minimised its window or moved it to another desktop, Calendar Desk brings that window back and does not restart anything. Give it a few seconds.
- The call may not be a Meet, Zoom, Teams, Webex or Whereby link. Other links are listed as normal links under the event.
- If your browser or the meeting app asks for permission, allow it once.

## The Calendar window is gone

Closing the last Calendar window can leave Calendar Desk running without one. Click **Open Calendar Desk** in the Calendar Desk menu: Calendar Desk restarts the app and a window opens. If that does not help, quit the app from the Dock and try again.

## ⌘Q in the Calendar Desk window asks "Quit Firefox or close current tab?"

That question comes from Firefox, which runs the Calendar Desk window. It is not a Calendar Desk message and nothing is wrong. Choose **Quit Firefox** to quit the Calendar Desk window (or **Close current tab** to keep it). If Firefox asks whether to quit, update Calendar Desk.

## Events are missing or late

- Calendar Desk shows today and tomorrow, and hides events you declined and cancelled events.
- Calendars you switched off in Google Calendar are not shown.
- With a private address (not the live sign-in), Google can take up to a few hours to update the feed.
- Live mode asks Google at most every 5 minutes. **Refresh Now** reloads sooner.

## macOS will not open Calendar Desk

Until a release is notarized by Apple, macOS asks you to approve Calendar Desk in System Settings:

1. Double-click **Calendar Desk** and click **Done** (not Move to Trash).
2. Open **System Settings > Privacy & Security**, scroll to **Security**, and click **Open Anyway** next to "Calendar Desk was blocked".
3. Enter your Mac password (an administrator account; a standard user needs an administrator). Open Calendar Desk again.

On macOS 13 and 14, Control-click the app and choose **Open** instead. More in [First time you open it](install.md#first-time-you-open-it-macos-warnings).

## Open at login does not stay on

**Open at login** is off by default and Calendar Desk never switches it on by itself. Switch it on in **Settings & More…** and read the message Calendar Desk shows if macOS refuses. You can check and change it in **System Settings > General > Login Items**.

## I want to remove the tools Calendar Desk installed

See [Requirements and how to remove them](install.md#requirements-and-how-to-remove-them).

## I used the early NextCal build

Calendar Desk copies your settings once from the early build's folder `~/.config/nextcal` into `~/.config/manly-calendar` and never changes or deletes the early folder, and "Uninstall Calendar Desk…" with "Also delete my settings" ticked does not touch it either. The early build may still be installed, so it is yours to remove: quit it, drag NextCal.app to the Trash, switch it off in System Settings, General, Login Items, and delete that folder by hand if you want it gone. If you ticked "Also delete my settings" and the early folder still exists, installing Calendar Desk again copies the early settings again (including your private calendar address). To avoid it, remove the early folder by hand first.

## Report a problem

Open an [issue](https://github.com/manlybeachlabs/manly-calendar/issues) and say which macOS version you use, which Calendar Desk version (Settings & More… shows it) and what you did. Never paste cookies, API keys or your private calendar address.
