# Calendar window: menus, settings and Dock icon: test cases

What the Calendar app's window does besides showing Google Calendar (the code is `Sources/CalendarDesk/DockIcon.swift`, `MenuBar.swift`; the behaviour is described in [how-it-works.md](how-it-works.md)). Two kinds of check:

- **Auto**: `Tests/run.sh` on any Mac. The script that runs inside the Calendar app is loaded with small stand-ins for Firefox (`Tests/hook/hook.test.mjs`, needs `node`; skipped without it) and its functions are called. No window, no Calendar app, no account.
- **Real app**: run in a macOS 26.6.2 test machine with the real Calendar app, on 2026-12-02. The status says whether it was run.

| Case | What is checked | Surface | Evidence | Status |
|---|---|---|---|---|
| CASE-WIN-01 | The script is valid and does not change unless the code does | `--dock-hook-script` | `dock-hook-script` | Auto, pass |
| CASE-WIN-02 | First install writes the script, the picture, the style and the preference; the same again writes nothing; a new day writes only the picture | `--dock-hook-test` | `dock-hook-install` | Auto, pass |
| CASE-WIN-03 | A style file that is not Calendar Desk's is never overwritten | `--dock-hook-test` | `dock-hook-install` ("a style file that is not ours stays") | Auto, pass |
| CASE-WIN-04 | A profile with another style file is not reported as ready | `--dock-hook-test` | `dock-hook-install` | Auto, pass |
| CASE-WIN-05 | The application menu's Settings… is renamed; Set as Default, Share, Touch Bar and About Firefox are removed | script with stand-ins | `hook-menus` | Auto, pass |
| CASE-WIN-06 | History, Bookmarks, Profiles and Help are hidden, and stay hidden when Firefox shows them again | script with stand-ins | `hook-menus` | Auto, pass |
| CASE-WIN-07 | File, View and Tools keep exactly the listed items; separators only between two visible items; a hidden item that Firefox shows again is hidden again | script with stand-ins | `hook-menus` | Auto, pass |
| CASE-WIN-08 | Tools gets **Browser Settings (advanced)…**; tweaking a window twice changes nothing more | script with stand-ins | `hook-menus` | Auto, pass |
| CASE-WIN-09 | A settings tab of the browser that nobody asked for through the advanced item is closed and Calendar Desk's Settings open; the advanced item's tab stays; moving inside it does not close it; a second one is closed again; other pages are never touched | script with stand-ins | `hook-menus` | Auto, pass |
| CASE-WIN-10 | The Dock menu gets **Calendar Desk Settings…** first, once, and loses New Private Window | script with stand-ins | `hook-menus` | Auto, pass |
| CASE-WIN-11 | Settings open with `open -b` when Calendar Desk runs, and with `--args --show-settings` when it does not (arguments would start a second copy) | script with stand-ins | `hook-menus` | Auto, pass |
| CASE-WIN-12 | The Calendar app starts through its own app file (own icon, no Firefox logo) and the date icon is current before it starts | `--open-table` | `open-table` | Auto, pass |
| CASE-WIN-13 | The shortened settings page: only Web applications, Privacy and security, Appearance, Downloads, Tabs and browsing, Accessibility, Permissions and data; the bottom links gone; one line about Calendar Desk's settings | Calendar app | VM screenshot | Real app, pass |
| CASE-WIN-14 | Application menu: **Calendar Desk Settings…** (⌘,), Services, Hide/Quit with the app's name; Edit, View, Tools, Window; no History, Bookmarks, Help | Calendar app | VM screenshots | Real app, pass |
| CASE-WIN-15 | **Calendar Desk Settings…** opens Settings & About when Calendar Desk runs, and starts Calendar Desk and opens it when it does not | Calendar app | VM screenshots | Real app, pass |
| CASE-WIN-16 | Dock menu of the running Calendar app lists **Calendar Desk Settings…** first | Calendar app | VM screenshot | Real app, pass |
| CASE-WIN-17 | Dock icon shows today's date at start and changes at midnight while running; survives a Dock restart | Calendar app | VM screenshots | Real app, pass |
| CASE-WIN-18 | A second copy of Calendar Desk hands over and quits; with `--show-settings` it asks the first to open its settings | Calendar Desk | VM (copy started while another ran) | Real app, pass |
| CASE-WIN-19 | **Browser Settings (advanced)…** opens the browser's settings and keeps the tab | Calendar app | VM screenshot | Real app, pass |
| CASE-WIN-20 | The shortcut ⌘, in the Calendar window | Calendar app | not run (the test tool cannot press the comma key) | Not run |

## Proofs that the Auto checks can fail

Each rule was changed on purpose in a copy of the script (`HOOK_SOURCE=<file> node Tests/hook/hook.test.mjs`) and the run showed the matching check red: Help no longer hidden, a request not closing the unasked settings tab, the not-running start without `--show-settings`, an extra item kept in Tools (this one first slipped through; the exact-list check was added), New Private Window kept in the Dock menu, and the menu label not set.

## Known limits

- The script uses Firefox's `ctypes` to reach Cocoa (the Dock icon and the application menu); Mozilla may remove it. The app then keeps working: only the Dock date, the app-menu changes and the app name in its menu fall back to Firefox's.
- The application menu is rebuilt by Firefox each time it opens, so the script changes it again within a quarter of a second; the original items may flash for that moment.
