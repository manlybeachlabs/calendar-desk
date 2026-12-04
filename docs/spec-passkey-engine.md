# Spec: passkeys in the Calendar window (the Mozilla-signed engine)

Status: approved direction (owner, 3 Dec 2026 11:07, option (a)); this file is the design.

## Why

Firefox uses macOS passkeys (iCloud Keychain, phone, Touch ID) only when its own program carries Apple's entitlement
`com.apple.developer.web-browser.public-key-credential`, granted to Mozilla (Team ID `43AQ936H96`). firefoxpwa rewrites the
engine's Info.plist and re-signs it ad hoc on every start, so the entitlement is gone and Firefox falls back to "Touch your
security key". The lab showed that a firefoxpwa web app run on Mozilla's untouched Firefox (plus firefoxpwa's two start-up
files) gets the macOS passkey sheet.

## Design

### Where the engine comes from

- Mozilla's official download only: `https://download.mozilla.org/?product=firefox-latest-ssl&os=osx` (the same file the
  install script already downloads for firefoxpwa; about 167 MB, about 530 MB on disk).
- Before use, on the pristine copy in the read-only mounted disk image: `codesign --verify --deep --strict` passes,
  `TeamIdentifier=43AQ936H96`, `Identifier=org.mozilla.firefox`, and the entitlement above is present. Anything else: not
  used, deleted.
- Never re-signed, never Info.plist patched, never quarantine-stripped by us (curl and ditto do not add quarantine).
- Calendar Desk adds three small files and nothing else, all under `Contents/Resources/`:
  `_autoconfig.cfg` and `defaults/pref/autoconfig.js` (firefoxpwa's start-up files, MPL 2.0, which load the web app code from
  the profile) and `distribution/policies.json` (`DisableAppUpdate`: Firefox must not update itself; Calendar Desk does it).
- After adding them: `codesign --verify --deep --strict -vvvv` must complain about exactly these three `file added` lines and
  nothing else (every nested program still `validated`, no `modified` or `missing`). This is the "Mozilla's signature
  untouched" check, run at install and at each update.

### Where it lives

`~/Library/Application Support/Calendar Desk/Engine/Firefox.app`. With `NEXTCAL_HOME` set (tests, scratch runs):
`$NEXTCAL_HOME/engine/Firefox.app`. `NEXTCAL_ENGINE_DIR` overrides both. A marker `engine-failed` next to it records a failed
start (with the engine version).

### How it gets there

- New installs: the Welcome window's install script already downloads Mozilla's disk image for the firefoxpwa engine. After
  installing that, it calls `CalendarDesk --install-engine --from <dmg>` with the same file: no second download.
- Existing users (update from 0.2.0): Calendar Desk, on its real launch with the Calendar app set up and no usable engine,
  downloads the disk image in the background (at most one try per hour, logged in `engine.log` in the settings folder) and
  installs it. Until then the window opens as today.
- The fetch state (`engine-fetch.txt` in the settings folder): the last attempt, the last good check (0 = none yet; it is not a
  progress), "1" when the last attempt failed, a refused version, the process number of the Calendar Desk whose attempt is
  running, and why the last attempt failed. An attempt is marked running, not failed, while it runs: when Calendar Desk is quit
  or updated during it (closing the Calendar window quits it too), the next start sees the attempt cut off and tries again at
  once, resuming the bytes on disk. 0.2.1 marked every attempt failed before it began and then waited a day, so a quit during
  the download left people without passkeys for a day (the owner's Mac, 3 Dec: the whole disk image was on disk, never
  installed); a "failed" in a 0.2.1 file is therefore tried again at once. A real failure with no engine waits an hour.
- The download is a child of Calendar Desk that ends when Calendar Desk quits; one left running by an older version is stopped
  first. A stall of a minute ends the try (no hang). The menu shows its progress ("Touch ID sign-in: downloading… 45%"), or
  the failure in plain words with **Touch ID sign-in: Try the Download Again**.

### Moving a running window onto the engine

- When the engine is ready (or an update waits in `Firefox.app.next`) and the Calendar window runs on firefoxpwa's engine,
  Calendar Desk asks once per engine version: "Turn on Touch ID sign-in?" ("Sign in to Google with Touch ID or your phone
  instead of typing your password. The Calendar window closes and opens again in a few seconds. Nothing is lost.") with
  **Restart Now** and **Not Now**. It never closes the window without asking. After Not Now, the menu keeps **Turn On Touch
  ID Sign-In…**, which asks the same question again. The words are written for someone who has never heard of Firefox,
  engines or passkeys (owner, 4 Dec); a second version that leads with the restart ("Restart the Calendar window?") is kept
  in `PasskeyQuestion` and shown with `NEXTCAL_PASSKEY_WORDS=b`.
- The restart asks the window to quit as Cmd-Q does and starts it again through the usual cold start (which swaps a waiting
  update in). The tabs come back by themselves: the profile has `browser.startup.page = 3` (set up since 0.2.0). Same profile,
  so the Google sign-in stays. The window's quit hook asks Calendar Desk to quit too; during the restart that one request (a plain quit from another program) is refused; a logout, restart or shutdown and
  Calendar Desk's own quit (Sparkle, Quit) are not. A plain quit from Activity Monitor or a script during those 60 s is refused
  too (it cannot be told from the hook's).
- macOS checks a newly copied app at its first start (Gatekeeper; 86 to 141 s for Mozilla's Firefox on a Mac mini, 3 Dec), and
  the window waited that long. So after installing, Calendar Desk runs the new Firefox once with `--version` in the background
  (still "checking" in the menu) and only then asks; the check stays valid when `Firefox.app.next` is moved into place.
- The "Touch your security key" note says what is going on: Touch ID sign-in is getting ready (with the percent), the
  download did not finish (why; it tries again within the hour), or it is ready (the menu item that turns it on). Calendar Desk keeps `chrome/user/passkey-note.txt` in the
  profile current; the window's script reads it each time the popup shows (a window started by an older version shows the
  old note until it restarts).
- `CalendarDesk --install-engine [--from <dmg>]` and `CalendarDesk --engine-status` are also there by hand.

### How the Calendar window starts with it

Calendar Desk starts the engine through LaunchServices (`open -n -a <engine> --args ...`), with firefoxpwa's own arguments and the
existing profile. Not as its own child process: macOS attributes the passkey permission to the app that started a child, so
the first-use prompt read "Allow <parent app> to access your accounts with saved passkeys?" (seen in the real-app test); started
through LaunchServices, Firefox is its own app and the prompt reads "Allow Firefox ...", as with a normal Firefox. The arguments:
`<engine>/Contents/MacOS/firefox --class FFPWA-<site> --name FFPWA-<site> --profile <firefoxpwa>/profiles/<profile> --pwa <site>
[--url <page>]`. Before a cold start it copies firefoxpwa's profile files (`userchrome/profile`) into the profile when they are
newer, as firefoxpwa does. Everything else is unchanged:

| Thing | With the engine | Same as today? |
|---|---|---|
| Profile, Google sign-in | the same firefoxpwa profile folder; nothing moved or copied | yes |
| Dock icon with today's date | the engine starts through the app file (below), so the Dock shows the app file's icon (today's date) from the first moment, never the Firefox logo | yes |
| App menu items, Settings & More, Quit | the same boot script (About/Hide/Quit Calendar Desk, Settings & More…) | yes |
| Quit | Cmd-Q quits the window and the menu bar program, as today | yes |
| Open at login | only the menu bar program, as today | yes |
| One instance | `pgrep` on `firefox --class FFPWA-<site>` finds either engine; a running window is never started twice | yes |
| The app file `~/Applications/Calendar Desk.app` (Spotlight, a pinned Dock item) | its starter is replaced by a short script that opens Calendar Desk (which opens the window with the engine); it falls back to firefoxpwa when Calendar Desk is not there. Re-applied whenever firefoxpwa rewrites the app file | the window opens the same way |
| Bold app name in the menu bar, Dock label, Cmd-Tab | Calendar Desk: the Dock label and Cmd-Tab come from the app file; the boot script sets the menu bar name at the start (LaunchServices display name). The menu bar may show "Firefox" for about a tenth of a second while the window starts | almost |

Why the app file: started as Firefox.app (0.2.1), macOS showed Firefox's icon and name on the Dock until the boot script
replaced the icon (several seconds). Since 0.2.2 Calendar Desk runs `open -n -a <app file> --args --calendar-desk-engine <the
arguments above>`; the app file's starter (written by Calendar Desk) sees the first argument and `exec`s the engine's program.
LaunchServices started the app file, so the Dock tile and Cmd-Tab are the app file's (its icon is today's date); the process is
still Mozilla's signed program with its passkey entitlement, so the passkey prompt is unchanged ("Allow Firefox ..."). When the
app file's starter is not ours (firefoxpwa rewrote it, or the app file is gone) Calendar Desk writes it again before the start, or
falls back to starting Firefox.app as in 0.2.1. Without a usable engine (an update from 0.2.0, before Mozilla's copy is
downloaded) the same starter has a second line: `--calendar-desk-firefoxpwa` runs firefoxpwa's own start, so that window too
shows the app file's icon and name (started as Calendar Desk's child, it showed the Firefox logo). The menu bar name comes from the program's Info.plist, which cannot change
without breaking Mozilla's signature; the boot script renames the running app instead.

### Firefox updates

- Firefox's own updater is off (policy). Calendar Desk checks once a day (and at start) which version Mozilla's download link
  points to; when it is newer than the engine it downloads, verifies and prepares `Firefox.app.next`; the swap happens only
  when the Calendar window is not running (at the next start), never under a running window.
- The engine is used only when its version is not older than the profile's last Firefox version (`compatibility.ini`), so
  Firefox never shows its "older version" stop.

### When the engine is missing or fails

- Missing, not verified, older than the profile, or marked failed: the window opens exactly as today (firefoxpwa's engine)
  and the in-window "Try another way" note stays the help for passkeys.
- The engine started but its process ended before a window showed: Calendar Desk writes `engine-failed` (with the version and
  the time), opens the window as today, and does not try the engine again until a new engine version is installed or the
  person runs Set Up Calendar Desk again.
- The fallback passes `--allow-downgrade` to Firefox, because the profile may last have been used by the newer engine.

## Tests (no network, no screen)

`CalendarDesk --engine-table` prints the route decisions (engine / firefoxpwa and why) for: no engine, ready, older than the
profile, failed marker, running already, unverified. `--engine-seal-check` parsing is tested on recorded codesign output (pass:
only our three files added; fail: a modified file, a missing file, a fourth added file, another Team ID). `--engine-loader-script`
prints the app-file starter. Version comparison and `compatibility.ini` parsing have golden lines. `--engine-switch-table` prints
the passkey state, its menu row and popup note per case, and the restart question;
`--engine-fetch-due` says whether the background fetch would try now from the real state file (the tests replay the owner's
file of 3 Dec).

## Real-app proof

T1 sheet side by side with Safari; T2 demo passkey on webauthn.io with a fake name (stop at Touch ID or password); T3 Cancel
and "Try another way" still fine; T4 an old build's throw-away profile with a marker cookie and storage, then the new build:
marker kept, no sign-in, no reinstall.
