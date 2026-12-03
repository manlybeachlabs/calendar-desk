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
prints the app-file starter. Version comparison and `compatibility.ini` parsing have golden lines.

## Real-app proof

T1 sheet side by side with Safari; T2 demo passkey on webauthn.io with a fake name (stop at Touch ID or password); T3 Cancel
and "Try another way" still fine; T4 an old build's throw-away profile with a marker cookie and storage, then the new build:
marker kept, no sign-in, no reinstall.
