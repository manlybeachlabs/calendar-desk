# Calendar window: menus, settings and Dock icon: test cases

What the Calendar app's window does besides showing Google Calendar (the code is `apps/macos/Sources/CalendarDesk/DockIcon.swift`, `MenuBar.swift`; the behaviour is described in [how-it-works.md](how-it-works.md)). Two kinds of check:

- **Auto**: `apps/macos/Tests/run.sh` on any Mac. The script that runs inside the Calendar app is loaded with small stand-ins for Firefox (`apps/macos/Tests/hook/hook.test.mjs`, needs `node`; skipped without it) and its functions are called. No window, no Calendar app, no account.
- **Real app**: run in a macOS 26.6.2 test machine with the real Calendar app, on 2026-12-02. The status says whether it was run.

| Case | What is checked | Surface | Evidence | Status |
|---|---|---|---|---|
| CASE-WIN-01 | The script is valid and does not change unless the code does | `--dock-hook-script` | `dock-hook-script` | Auto, pass |
| CASE-WIN-02 | First install writes the script, the picture, the style and the preference; the same again writes nothing; a new day writes only the picture | `--dock-hook-test` | `dock-hook-install` | Auto, pass |
| CASE-WIN-03 | A style file that is not Calendar Desk's is never overwritten | `--dock-hook-test` | `dock-hook-install` ("a style file that is not ours stays") | Auto, pass |
| CASE-WIN-04 | A profile with another style file is not reported as ready | `--dock-hook-test` | `dock-hook-install` | Auto, pass |
| CASE-WIN-05 | The application menu has an About item and Settings & More…; Set as Default, Share and Touch Bar are removed | script with stand-ins | `hook-menus` | Auto, pass |
| CASE-WIN-06 | History, Bookmarks, Profiles and Help are hidden, and stay hidden when Firefox shows them again | script with stand-ins | `hook-menus` | Auto, pass |
| CASE-WIN-07 | File, View and Tools keep exactly the listed items; separators only between two visible items; a hidden item that Firefox shows again is hidden again | script with stand-ins | `hook-menus` | Auto, pass |
| CASE-WIN-08 | Tools gets **Advanced Browser Settings…**; tweaking a window twice changes nothing more | script with stand-ins | `hook-menus` | Auto, pass |
| CASE-WIN-09 | A settings tab of the browser that nobody asked for through the advanced item is closed and Calendar Desk's Settings open; the advanced item's tab stays; moving inside it does not close it; a second one is closed again; other pages are never touched | script with stand-ins | `hook-menus` | Auto, pass |
| CASE-WIN-10 | The Dock menu gets **Settings & More…** first, once, and loses New Private Window | script with stand-ins | `hook-menus` | Auto, pass |
| CASE-WIN-11 | Settings open with `open -b` when Calendar Desk runs, and with `--args --show-settings` when it does not (arguments would start a second copy) | script with stand-ins | `hook-menus` | Auto, pass |
| CASE-WIN-12 | The Calendar app starts through its own app file (own icon, no Firefox logo) and the date icon is current before it starts | `--open-table` | `open-table` | Auto, pass |
| CASE-WIN-13 | The shortened settings page: only Web applications, Privacy and security, Appearance, Downloads, Tabs and browsing, Accessibility, Permissions and data; the bottom links gone; one line about Calendar Desk's settings | Calendar app | VM screenshot | Real app, pass |
| CASE-WIN-14 | Application menu: **Settings & More…** (⌘,), Services, Hide/Quit with the app's name; Edit, View, Tools, Window; no History, Bookmarks, Help | Calendar app | VM screenshots | Real app, pass |
| CASE-WIN-15 | **Settings & More…** opens Settings & More when Calendar Desk runs, and starts Calendar Desk and opens it when it does not | Calendar app | VM screenshots | Real app, pass |
| CASE-WIN-16 | Dock menu of the running Calendar app lists **Settings & More…** first | Calendar app | VM screenshot | Real app, pass |
| CASE-WIN-17 | Dock icon shows today's date at start and changes at midnight while running; survives a Dock restart | Calendar app | VM screenshots | Real app, pass |
| CASE-WIN-18 | A second copy of Calendar Desk hands over and quits; with `--show-settings` it asks the first to open its settings | Calendar Desk | VM (copy started while another ran) | Real app, pass |
| CASE-WIN-19 | **Advanced Browser Settings…** opens the browser's settings and keeps the tab | Calendar app | VM screenshot | Real app, pass |
| CASE-WIN-20 | The shortcut ⌘, in the Calendar window | Calendar app | not run (the test tool cannot press the comma key) | Not run |
| CASE-WIN-21 | The Calendar app is renamed to Calendar Desk once: not when it already has the name, not while it runs, not when another app (Calendar Desk's own program copied there) already has that name in the same Applications folder | `--rename-table` | `rename-table` | Auto, pass |
| CASE-WIN-22 | Opening Calendar Desk opens the Calendar window; not at login, not for the settings, not in the background, not before the Calendar app is set up | `--launch-table` | `launch-table` | Auto, pass |
| CASE-WIN-23 | Opening Calendar Desk again: the Welcome window while setup is unfinished, else the Calendar window, else the settings | `--launch-table` | `launch-table` | Auto, pass |
| CASE-WIN-24 | The Calendar window starts the menu bar program in the background (`-g`, `--background`) | script with stand-ins | `hook-menus` | Auto, pass |
| CASE-WIN-25 | No timer runs before the window is up; then the 5 s and 0.25 s timers start once; looking at the application menu without Cocoa does nothing | script with stand-ins | `hook-menus` | Auto, pass |
| CASE-WIN-26 | Open Calendar Desk: the Calendar window opens named Calendar Desk, with the date icon in the Dock, the menu bar item, lean menus and no browser buttons in the title bar | Calendar Desk + Calendar app | VM screenshot | Real app, pass |
| CASE-WIN-27 | Start only the Calendar app: the menu bar item appears | Calendar app | VM run: three cold starts, no crash, menu bar item each time | Real app, pass |
| CASE-WIN-28 | Calendar app closed, Calendar Desk running: opening Calendar Desk again opens the Calendar window | Calendar Desk | VM | Real app, pass |
| CASE-WIN-34 | The application menu has Check for Updates… right under About Calendar Desk, once; choosing it starts a copy with `--check-for-updates` (fake Cocoa; the real menu is checked by hand in the Calendar window) | script with stand-ins | `hook-menus` | Auto, pass (real window: to check) |
| CASE-WIN-29 | The Calendar app survives repeated cold starts (an earlier build closed Firefox when the menu timer ran before the menu bar existed) | Calendar app | VM loop (3 cold starts) | Real app, pass |
| CASE-WIN-30 | A test copy with its own bundle id reaches only itself: the boot script's bundle id follows the copy, and its Quit and Settings & More… use that id (an earlier test copy's quit reached the installed Calendar Desk) | `--dock-hook-bundle-test`, `--dock-hook-script` | `dock-hook-bundle-id`, `quit-cleanup-call`, `owner2-hook` | Auto, pass |
| CASE-WIN-31 | No question about quitting and no Restore Session page after a crash: the six profile settings are written | `--setup-calendar-app --dry-run` | `t2-quit-prefs` | Auto, pass |
| CASE-WIN-32 | Google's sign-in page is never restyled: style rules apply to calendar.google.com only | `DockIcon.swift` | `t7-moz-document-scope`, `t7-no-accounts-domain`, `t7-header-markers`, `t7-no-google-menu-text` | Auto, pass |
| CASE-WIN-33 | The launch gate file is private (mode 600, no page address in it) and deleted at launch and quit | `--gate-sim`, `--gate-cleanup` | `gate-file-privacy`, `gate-file-cleanup`, `launch-path-call` | Auto, pass |

## Proofs that the Auto checks can fail

Each rule was changed on purpose in a copy of the script (`HOOK_SOURCE=<file> node apps/macos/Tests/hook/hook.test.mjs`) and the run showed the matching check red: Help no longer hidden, a request not closing the unasked settings tab, the not-running start without `--show-settings`, an extra item kept in Tools (this one first slipped through; the exact-list check was added), New Private Window kept in the Dock menu, and the menu label not set.

## Found while testing

- The menu timer ran 0.25 s after the script loaded, before the application menu had items; asking Cocoa for item 0 raised an exception that closed Firefox. The timers now start after the window is up and every Cocoa step is checked first (CASE-WIN-25).
- After a crash at start Firefox asks to open in Troubleshoot Mode, which switches the script off. That only happened after the crash above.

## Known limits

- The script uses Firefox's `ctypes` to reach Cocoa (the Dock icon and the application menu); Mozilla may remove it. The app then keeps working: only the Dock date, the app-menu changes and the app name in its menu fall back to Firefox's.
- The application menu is rebuilt by Firefox each time it opens, so the script changes it again within a quarter of a second; the original items may flash for that moment.
