# Calendar browsing: test cases

The scenarios in [spec-calendar-browsing.md](spec-calendar-browsing.md) own the expected behaviour. This file lists every scenario as a case and records how it is checked.

- **Auto**: `apps/macos/Tests/run.sh` on any Mac (no Calendar app, no Google account, no window). The evidence column names the check as it prints in the run.
- **Real app**: needs the real Calendar app (Firefox PWA); run on a macOS test machine. The status says whether it was run.
- **None**: needs a person looking or typing; not covered by a script.

Status today: all Auto cases pass (`apps/macos/Tests/run.sh`, 2026-12-01). The cases that need the real Calendar app were run on a macOS 26.6.2 test machine on 2026-12-01 and pass; only CASE-BROWSE-32 (keyboard) has not been run. Each Auto check was shown to fail when its rule was broken on purpose (10 changes, each turned the matching check red); see the end of this page.

| Case | Focus | Scenarios | Surface | Type / priority / tier | Evidence | Status |
|---|---|---|---|---|---|---|
| CASE-BROWSE-01 | Row opens the week view of the event's day with its id (Ho Chi Minh) | FLOW-01-M1, M2, O1, O2, O4 | `--week-view-table` | Main / Must / Auto | `week-view-hcm`, `week-view-shape` | Pass |
| CASE-BROWSE-02 | Same events in Los Angeles: the day follows the viewer, all-day keeps its date | FLOW-01-O1, O3 | `--week-view-table` | Odd / Must / Auto | `week-view-la`, `week-view-shape` | Pass |
| CASE-BROWSE-03 | Private calendar address: day only, no id; empty or missing id | FLOW-01-O5 | `--week-view-table`, `--click-all` | Odd / Must / Auto | `week-view-hcm` rows "no id", "empty id", "no link"; `click-all-sample` | Pass |
| CASE-BROWSE-04 | Every row click goes to the Calendar app, never the browser | FLOW-01-M1 | `--click-all` | Main / Must / Auto | `row-click-opens-calendar-app`, `click-all-browse`, `click-all-sample` | Pass |
| CASE-BROWSE-05 | Row click, Calendar app not set up or connector missing: default browser | FLOW-01-E1, FLOW-02-O3, FLOW-03-E1, FLOW-04-E1, FLOW-05-E2 | `--open-table` | Error / Must / Auto | `open-table` (first block) | Pass |
| CASE-BROWSE-06 | Which links get a Join button; look-alike hosts; first call link wins | FLOW-02-O1, FLOW-02-O2 | `--link-routes`, `--dump` | Odd / Must / Auto | `link-routes` (call links block), `menu-browse-0800` (no Join on "Room only", "Unknown call tool") | Pass |
| CASE-BROWSE-07 | Join target per provider: Meet in the Calendar app; Zoom, Teams, Webex, Whereby in the browser | FLOW-02-M1, M2 | `--click-all` | Main / Must / Auto | `click-all-browse`, `join-meet-in-calendar-app`, `join-non-google-in-browser`, `link-routes` | Pass |
| CASE-BROWSE-08 | Join and the row are separate targets; Join does not open the event | FLOW-02-M1, M2 | `--click-all` | Main / Must / Auto | `click-all-browse` (a `row` line and a `join` line per meeting) | Pass |
| CASE-BROWSE-09 | The "Join “title”" menu item (⌘J) follows the Join rule | FLOW-02-M3 | `--click-all`, `--menu` | Main / Should / Auto | `click-all-browse` (`menu Join` line), `menu-0900` | Pass |
| CASE-BROWSE-10 | Unsafe call link does nothing | FLOW-02-E1 | `--link-routes` | Error / Must / Auto | `link-routes`, `open-link-clicks` | Pass |
| CASE-BROWSE-11 | Link routing table: Google hosts in the Calendar app, others in the browser | FLOW-03-M1, M2, O2 | `--link-routes`, `--open-link` | Main / Must / Auto | `link-routes`, `open-link-clicks` | Pass |
| CASE-BROWSE-12 | Links are capped at 3 with "+N more", which opens the event | FLOW-03-M3 | `--menu`, `--click-all` | Main / Should / Auto | `menu-0900`, `menu-browse-0800`, `click-all-browse` (`more` line) | Pass |
| CASE-BROWSE-13 | `javascript:`, `file:`, `data:`, `mailto:`, custom schemes, no host, no scheme, empty, over 4096 characters: never opened, never listed | FLOW-03-O1, O3 | `--link-routes`, `--open-link`, `--menu` | Error / Must / Auto | `link-routes`, `open-link-clicks`, `unsafe-links-never-open`, `menu-browse-0800` (description with unsafe links lists only safe ones) | Pass |
| CASE-BROWSE-14 | "Open Calendar Desk" brings the window to the front (no page), starts the app if not running | FLOW-04-M1, M2 | `--click-all`, `--open-table` | Main / Must / Auto (decision) | `click-all-*` (`menu Open Calendar Desk -> calendar-app (bring to front)`), `open-table` | Pass |
| CASE-BROWSE-15 | The real window comes to the front; one window; no tab reloaded | FLOW-04-M1 | Calendar app | Main / Must / Real app | steps V4, V5 | Pass (macOS 26.6.2 test machine, 2026-12-01): the window came to the front, one window, tabs unchanged, the marker tab untouched; also after a cold start, the window is in front of the app that was in front |
| CASE-BROWSE-16 | Ten quick clicks leave one window and one process | FLOW-04-O1 | Calendar app | Odd / Should / Real app | step V12 | Pass (macOS 26.6.2 test machine, 2026-12-01): ten quick calls with the same page left one process, one window and one new tab; ten calls with no page from a cold start left one process, one window and one tab |
| CASE-BROWSE-17 | A link opens a new tab: the settings and the launch command are right | FLOW-05-M1 | `--setup-calendar-app --dry-run`, `--open-table` | Main / Must / Auto | `new-tab-settings`, `setup-dry-run`, `open-table` (last lines) | Pass |
| CASE-BROWSE-18 | A link opens a new tab in the real window and the first tab is not reloaded | FLOW-05-M1, FLOW-03-M1 | Calendar app | Main / Must / Real app | steps V3, V5, V6 | Pass (macOS 26.6.2 test machine, 2026-12-01): each link and the menu row opened a new tab; the first tab was not reloaded; signed out, Google redirects the pages |
| CASE-BROWSE-19 | Decision for every window state; only a process with no window at all is stopped | FLOW-05-O1, O2, O3, O4, E1 | `--open-table`, `--window-table` | Main / Must / Auto | `open-table`, `window-table`, `never-stop-an-app-with-a-window` | Pass |
| CASE-BROWSE-20 | Minimised, another desktop, closed window with the process alive: same process, one window | FLOW-05-O1, O2, O3 | Calendar app | Odd / Must / Real app | steps V7, V8, V9 | Pass (macOS 26.6.2 test machine, 2026-12-01): minimised then restored, same process; window on another desktop, same process; window closed with the process alive, then one new window, same process |
| CASE-BROWSE-21 | Not running, then quit and start again | FLOW-05-O4, O5, FLOW-04-M2 | Calendar app | Odd / Must / Real app | steps V10, V11 | Pass (macOS 26.6.2 test machine, 2026-12-01): a cold start with and without a page gave a new process, one window, one tab, and the Calendar window in front of the app that was in front. Quit with ⌘Q asks a Firefox question: known behaviour, not a defect (REQ-BROWSE-25) |
| CASE-BROWSE-22 | Connector missing: the click goes to the browser and nothing is stopped | FLOW-05-E2 | Calendar app | Error / Must / Real app | step V13 | Pass (macOS 26.6.2 test machine, 2026-12-01): with the connector moved away, Safari opened the page, the Calendar process and tabs were unchanged; connector restored |
| CASE-BROWSE-23 | Sections, running mark, upcoming only, by time of day | FLOW-06-M1, M2 | `--menu` | Main / Must / Auto | `menu-0900`, `menu-1020-running`, `menu-sections-by-time`, `menu-hides-finished` | Pass |
| CASE-BROWSE-24 | "No more meetings today" and the idle icon, exactly when nothing is left | FLOW-06-M3 | `--menu` | Main / Must / Auto | `menu-1730-nothing-left`, `idle-icon`, `no-more-line-too-early`, `no-more-line-when-done` | Pass |
| CASE-BROWSE-25 | All-day events, including three days | FLOW-06-O1 | `--menu`, `--click-all` | Odd / Must / Auto | `menu-browse-0800`, `menu-browse-after-midnight`, `click-all-browse` | Pass |
| CASE-BROWSE-26 | 50 meetings: all listed in order, every row opens | FLOW-06-O2 | `--menu`, `--click-all` | Odd / Should / Auto | `menu-50-events` | Pass |
| CASE-BROWSE-27 | Long title, accents and emoji | FLOW-06-O3 | `--menu` | Odd / Should / Auto | `menu-browse-0800` | Pass |
| CASE-BROWSE-28 | Empty calendar | FLOW-06-O4 | `--menu` | Odd / Must / Auto | `menu-empty` | Pass |
| CASE-BROWSE-29 | A meeting that began before midnight and still runs | FLOW-06-O5, FLOW-01-O2 | `--menu` | Odd / Must / Auto | `menu-browse-after-midnight` | Pass |
| CASE-BROWSE-30 | Loading, not connected, plain error line (no path, no raw error) | FLOW-06-E1 | `--menu`, `--status-lines` | Error / Must / Auto | `status-lines`, `status-lines-length`, `status-line-plain`, `status-line-has-no-path` | Pass |
| CASE-BROWSE-31 | Live updates paused line | FLOW-06-E2 | `--live-sim` | Error / Should / Auto | `live-guard` | Pass |
| CASE-BROWSE-33 | Cold start: ten fast requests with no page start the app once and leave one window with one tab; a page asked during the start opens once when the app is up (the latest wins) | FLOW-04-O2, FLOW-04-O3, REQ-BROWSE-22 | `--gate-table`, `--gate-sim` | Odd / Must / Auto + real app | `launch-gate-table`, `launch-gate-storm` (ten processes at once, a pretend app); step V12b | Auto: Pass (2026-12-01). Real app: Pass (macOS 26.6.2 test machine, 2026-12-01): ten requests with no page from a cold start left one process, one window, one tab; three different pages at once left one window with two tabs (the launching caller's page and the latest waiting page) |
| CASE-BROWSE-34 | The same page asked again within 2 seconds opens one tab; other pages each open | FLOW-01-O6, FLOW-03-O4, REQ-BROWSE-23 | `--gate-table`, `--gate-sim` | Odd / Should / Auto + real app | `launch-gate-table` (2 s lines), `launch-gate-storm` (last block); step V14 | Auto: Pass (2026-12-01). Real app: Pass (macOS 26.6.2 test machine, 2026-12-01): the same page ten times opened one new tab; five times in 1.3 seconds and then another page opened two tabs in total |
| CASE-BROWSE-35 | After a cold start the Calendar window is brought to the front | FLOW-04-M3, REQ-BROWSE-24 | `--open-table`, `--gate-table` | Main / Should / Auto + real app | `open-table` ("not running" lines), `launch-gate-table` (last line); steps V10, V11 | Auto: Pass (2026-12-01). Real app: Pass (macOS 26.6.2 test machine, 2026-12-01): after a cold start the Calendar window was in front of the app that was in front |
| CASE-BROWSE-36 | Install: the Terminal line says what to do if Apple's tools dialog is hidden, and the script asks that dialog to come forward; the Welcome window says "That did not finish. Press Install in Terminal to try again." when the script ended and a tool is still missing | (install flow, REQ-BROWSE-26) | `--print-install-script`, `--first-run-text`, `--welcome-transitions` | Error / Should / Auto + real app | `install-script-clt-dialog`, `first-run-text` (installFailed), `welcome-transitions`, `first-run-text-budget` | Auto: Pass (2026-12-01). Real app: Pass (macOS 26.6.2 test machine, 2026-12-01): Apple's tools dialog came in front of Terminal on a Mac without the tools; a real Ctrl-C at the Homebrew password prompt ended the script and the Welcome window showed "That did not finish. Press Install in Terminal to try again." |
| CASE-BROWSE-32 | Keyboard: arrow keys and Return on a row; the menu closes before a click opens anything; Join hover look | FLOW-01-E2 | the menu | Odd / Could / None | needs a person at the keyboard | Not run |

## What is not covered

- The real Calendar app: new tab, first tab not reloaded, window count, bring to front, minimised, another desktop, closed window with a live process, quit and restart, ten quick clicks (real app cases).
- A real Google account: event ids from the real service (the tests use ids made up in the same shape), the page an id opens, the signed-in state of an opened document.
- macOS cannot tell a minimised window, a window on another desktop and the leftover of a closed window apart in the window list; the real app cases check what the app really does in each.
- Hover and colour of the Join button, and keyboard use of the menu (CASE-BROWSE-32).

## Real Calendar app checks (real app)

Run on a macOS test machine (take a snapshot first) with Homebrew and Firefox PWA installed and the Calendar app set up by `CalendarDesk --setup-calendar-app`. No Google sign-in is needed: the signed-out app still opens the address (it goes through the sign-in page). Use a scratch settings folder (`NEXTCAL_HOME`) and leave `NEXTCAL_OPEN_LOG` unset, so the pages really open. `CalendarDesk --open-calendar [address]` is the same code as a click on a row, a link or Open Calendar Desk.

| Step | Action | Expected | Case |
|---|---|---|---|
| V1 | `CalendarDesk --setup-calendar-app` | The Calendar app exists; the new-tab settings are in its profile | 17 |
| V2 | Calendar app not running; `CalendarDesk --open-calendar` | The app starts, one window | 21 |
| V3 | `CalendarDesk --open-calendar https://calendar.google.com/calendar/u/0/r/week/2026/12/1` | Same process, one window, one tab, on the address (or on the sign-in page that continues to it) | 15, 18 |
| V4 | Another app in front; `CalendarDesk --open-calendar` | The Calendar window is in front; window count still 1 | 15 |
| V5 | Type a word in the sign-in page of tab 1, then `CalendarDesk --open-calendar https://docs.google.com/document/d/abc/edit` | A second tab; the word in tab 1 is still there (not reloaded) | 18 |
| V6 | Open the same address again | Still one window; tabs may grow, the first tab is unchanged | 18 |
| V7 | Minimise the window, then `CalendarDesk --open-calendar <address>` | Same process id; the window is back; one window | 20 |
| V8 | Move the window to another desktop and switch away, then `CalendarDesk --open-calendar <address>` | Same process id; the desktop with the window is shown in front; one window | 20 |
| V9 | Close the window (⌘W) with the app still running, then `CalendarDesk --open-calendar <address>` | A window opens; note whether the process id changed | 20 |
| V10 | Quit the app (⌘Q; Firefox may ask "Quit Firefox or close current tab?": answer it, known behaviour), then `CalendarDesk --open-calendar <address>` | The app starts on the address; one window; the window is in front of the app that was in front | 21, 35 |
| V11 | Quit the app, then `CalendarDesk --open-calendar` | The app starts; one window, in front | 21, 35 |
| V12 | App running: ten times `CalendarDesk --open-calendar <address>` (the same address) in quick succession | One process, one window, one new tab (not one per call) | 16, 34 |
| V12b | App not running: ten times `CalendarDesk --open-calendar` (no page) at once | One process, one window, one tab; the window is in front | 16, 33, 35 |
| V12c | App not running: three different addresses at once | One process, one window; the launching caller's page plus the latest waiting address, opened after the app is up | 33 |
| V14 | App running: the same address five times in two seconds, then another address | One new tab for the same address, one for the other | 34 |
| V13 | Hide the `firefoxpwa` command, then `CalendarDesk --open-calendar <address>` | The default browser opens the address; nothing is stopped; restore the command | 22 |

## Proof that the checks can fail

Each rule was broken on purpose, one at a time, and `apps/macos/Tests/run.sh` was run; the rule was restored afterwards.

| Broken on purpose | Checks that turned red |
|---|---|
| Event id left out of the address | `week-view-hcm`, `week-view-la` |
| `javascript:` and other schemes allowed | `link-routes`, `open-link-clicks`, `unsafe-links-never-open` |
| A minimised window treated as "no window" (app is stopped) | `never-stop-an-app-with-a-window`, `open-table`, `window-table` |
| Join always opens the Calendar app | `join-non-google-in-browser`, `click-all-browse`, `click-all-sample` |
| Meeting from before midnight dropped from Today | `menu-browse-after-midnight` |
| Finished meetings shown | `menu-hides-finished`, `menu-sections-by-time`, `menu-1020-running`, `menu-1730-nothing-left` |
| Setting for new tabs changed | `new-tab-settings`, `setup-dry-run` |
| Any host ending in "google.com" counted as Google | `link-routes` |
| Menu capped at 20 meetings | `menu-50-events` |
| Any host ending in a call service name counted as a call link | `link-routes` |
| Start window removed (every request launches again) | `launch-gate-table`, `launch-gate-storm` |
| Same-page window set to 0 | `launch-gate-table`, `launch-gate-storm` |
| No bring-to-front after a cold start | `open-table`, `launch-gate-table` |
| Script no longer asks Apple's dialog to come forward | `install-script-clt-dialog` |
| Failed install shows the first screen again | `welcome-transitions`, `first-run-text` |
