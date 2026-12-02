# Meeting reminders and several calendars and accounts: specification

**Status:** Draft for build (job 2), 2026-12-02 · **Why:** [discovery](research/discovery-reminders-accounts.md) ·
**Can it be done:** [feasibility](research/feasibility-reminders-accounts.md) · **Pictures:** `--reminder-preview` (early look)

The owner's brief: a small notice before each meeting (default 2 minutes; 0, 1, 5, 10 minutes or off), Notion Calendar's idea
but more like a native Mac app; a menu bar signal at minutes 1 and 0 that stops on a click, also when the notice is off; an
optional full-screen reminder like In Your Face; several Google calendars and accounts.

## Words used here

- **Meeting**: a timed event (not all-day) on a ticked calendar that the person has not declined, and whose Google type is not
  `focusTime`, `outOfOffice` or `workingLocation`. Only meetings remind. Tentative and not-yet-answered invites are meetings.
- **Lead time**: the "Remind me" setting: Off, When it starts (0), 1, 2 (default), 5 or 10 minutes before.
- **Mark**: a moment a reminder acts: the lead time, minute 1 (60 s before start) and minute 0 (the start).
- **Meeting key**: `account address | event uid | start` (a moved meeting has a new key).
- **Acted on**: the person clicked Join, Dismiss or Open Event for that meeting key (in the notice, the full-screen reminder or
  the menu).
- **Tags**: `[auto]` checked by `Tests/run.sh` with fake ICS data and a fake clock; `[app]` checked in the real app with fake
  ICS data on a test Mac; `[acct]` needs a throwaway Google test account (never the owner's).

## Settings and defaults (Settings & More)

| Setting | Values | Default | Stored |
|---|---|---|---|
| Remind me | Off, When it starts, 1, 2, 5, 10 minutes before | 2 minutes before | `~/.config/manly-calendar/reminders.json` |
| Animate the menu bar 1 minute before and at the start | on/off | on | same file |
| Cover the screen when a meeting starts | on/off | off | same file |
| Sound | No sound, Glass, Ping, Tink (system sounds, played once with the notice) | No sound | same file |
| Calendars (per account, per calendar) | ticked / not | Google's own tick, except holidays and birthdays: off | `calendars.json` |

Changes apply at once, to the next mark (no restart). The files survive a relaunch. A missing or damaged file means defaults.

## Requirements

### Notice (T1, T5)

| ID | Requirement | Tag |
|---|---|---|
| REQ-REM-01 | At the lead time before a meeting a notice appears in the top-right corner of the screen in use, 12 pt under the menu bar and 12 pt from the edge, 360 pt wide, above other windows, on every Space and over full-screen apps. It does not take the keyboard focus. | `[app]` |
| REQ-REM-02 | Look: the system material (`NSVisualEffectView`, `.popover`, behind-window), corner radius 16, a 0.5 pt hairline, the system shadow; system font: title 13 pt semibold, details 11 pt secondary; follows light and dark mode; a 4 pt bar in the calendar's colour at the left. | `[app]` |
| REQ-REM-03 | Content: title (one line, "…"), "start – end · calendar · account address", a countdown pill ("in 2 min", "in 1 min", "now", "started 3 min ago"), and buttons. With a call link: **Join** (accent, video symbol) and the call service name ("Google Meet", "Zoom" …). Without: **Open Event** and "No call link". Always **Dismiss**. A close × shows at the top-left on hover, as on system notifications. | `[auto]` text, `[app]` look |
| REQ-REM-04 | Join opens the call with the existing routing (REQ-BROWSE-06) and, for Google Meet, the meeting's account (REQ-ACC-08). Open Event opens the event page in the Calendar window (REQ-BROWSE-01, account-aware). Both close the notice, stop the menu bar signal and count as acted on. | `[auto]` route, `[app]` |
| REQ-REM-05 | The countdown updates each minute on the minute (not every second); at minute 0 the pill turns red and reads "now". | `[auto]` |
| REQ-REM-06 | The notice stays until acted on, or until 10 minutes after the start, then closes by itself. Dismiss (or ×) closes it and the same meeting key never shows a notice or full-screen reminder again, also after a relaunch (the acted-on list is kept for 24 h in `reminders-state.json`). | `[auto]` |
| REQ-REM-07 | Lead time "Off": no notice. "When it starts": the notice appears at minute 0. | `[auto]` |
| REQ-REM-08 | Sound: if chosen, played once when the notice appears; never on a countdown update. | `[auto]` |
| REQ-REM-09 | Meetings whose marks fall in the same minute share one notice, one row each (sorted by start, then title), each with its own Join; one Dismiss closes all. More than 3: 3 rows and "+N more · see the menu bar". A notice that is already open gets the new meeting as a row (no second window). | `[auto]` grouping, `[app]` |
| REQ-REM-10 | A meeting that starts while another is running still gets its notice (back-to-back calls). | `[auto]` |
| REQ-REM-11 | A meeting that was cancelled, declined, moved to another time, or whose calendar was unticked, closes its notice (or drops its row) within 5 s of the read that sees it. A moved meeting is reminded again for its new time. | `[auto]` |
| REQ-REM-12 | 60 s before each lead-time mark the app asks for one extra read (it goes through the refresh gate and LiveGuard; if refused, the last data is used). | `[auto]` |

### Menu bar signal (T2)

| ID | Requirement | Tag |
|---|---|---|
| REQ-REM-20 | Setting on: from minute 1 until the start the menu bar item has a soft accent-tinted capsule behind it that breathes (opacity 12 % → 32 % → 12 %, 2 s cycle, ease-in-out). | `[app]` |
| REQ-REM-21 | The signal runs whether the notice is on or off (owner's rule). | `[auto]` |
| REQ-REM-22 | At minute 0 the capsule turns red with white text "Title · now" and breathes between 78 % and 100 %. | `[auto]` text, `[app]` look |
| REQ-REM-23 | A click on the menu bar item stops the signal at once (on `menuWillOpen`). Default chosen (owner can change): a click during minute 1 stops the minute-1 glow; the start signal still comes at minute 0 unless the meeting was acted on. A click during minute 0 stops it for good. | `[auto]` |
| REQ-REM-24 | Without a click the signal stops by itself 5 minutes after the start, or when the meeting is acted on, cancelled or moved. | `[auto]` |
| REQ-REM-25 | Reduce Motion on: no breathing; a steady capsule with a 1 pt accent outline (minute 1) or steady red (minute 0). | `[app]` |
| REQ-REM-26 | The animation is Core Animation on the status button's layer (no redraw timer). VoiceOver label adds "starting in 1 minute" / "starting now". | `[app]` |

### Full-screen reminder (T3, T5)

| ID | Requirement | Tag |
|---|---|---|
| REQ-REM-30 | Setting on: at minute 0 of a meeting not yet acted on, a full-screen reminder covers every screen (a dimmed, blurred layer); the card is on the screen in use. It shows over full-screen apps and on every Space. | `[app]` |
| REQ-REM-31 | Card: "STARTING NOW" with a red dot, the title (40 pt bold, up to 2 lines), "start – end · calendar · account", **Join <service>** (accent, ↩) or **Open Event** (↩) without a call link, **Dismiss** (esc), and "Snooze 1 minute · S". Light and dark. | `[app]` |
| REQ-REM-32 | Keys: Return = Join (or Open Event), Esc = Dismiss, S = Snooze. Keys are ignored for the first 0.6 s so a word being typed does not hit a button. Clicking the dimmed area does nothing. | `[auto]` key table, `[app]` |
| REQ-REM-33 | Join opens the right call (as REQ-REM-04) and closes the reminder on every screen. Dismiss closes it; the same meeting key never shows it again. | `[auto]`, `[app]` |
| REQ-REM-34 | Snooze closes it and shows it once more 60 s later (only once per meeting; the second time has no Snooze). | `[auto]` |
| REQ-REM-35 | If the notice is open when the full-screen reminder shows, the notice closes (one reminder at a time). | `[auto]` |
| REQ-REM-36 | Two meetings starting together: one card for the first, with "+1 more meeting starting now · see the menu bar"; never two full-screen windows. | `[auto]` |
| REQ-REM-37 | It closes by itself 10 minutes after the start. | `[auto]` |

### Showing it everywhere (T1, T3)

| ID | Requirement | Tag |
|---|---|---|
| REQ-REM-40 | Notice and full-screen are Calendar Desk's own windows, not system notifications: no permission prompt; they show during Focus and Do Not Disturb. Settings says so in one line. | `[app]` |
| REQ-REM-41 | Panels: `NSPanel`, non-activating (notice), `collectionBehavior [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]`, level `.statusBar` (notice) and above `.screenSaver` −1 (full-screen). | `[app]` |
| REQ-REM-42 | Several screens: the notice on the screen with the active window (`NSScreen.main`); a screen plugged or unplugged while it is open moves it to the screen in use. | `[app]` |
| REQ-REM-43 | Screen sharing: both panels have `sharingType = .none`, so they are left out of screen capture where macOS allows. | `[app]` |

### On time (T7)

| ID | Requirement | Tag |
|---|---|---|
| REQ-REM-50 | Each mark acts less than 5 s after its time while the Mac is awake (one-shot timer for the nearest mark, tolerance 0.5 s, an activity assertion from 15 s before the mark until it fires). | `[auto]` planner, `[app]` timing |
| REQ-REM-51 | The plan is rebuilt on: new events, a settings change, wake, screens waking, a clock or time-zone change; and every 30 s as a safety net. | `[auto]` |
| REQ-REM-52 | After wake, within 5 s: a mark that passed while asleep shows its notice (with "started N min ago" if past the start) if the meeting has not ended and was not acted on; only the latest mark of a meeting acts (no burst of old reminders); the full-screen reminder shows only if the start passed less than 2 minutes ago. Meetings that ended are never reminded. | `[auto]` |
| REQ-REM-53 | At rest (no mark within 15 s, no animation) the app uses under 1 % CPU on average over 60 s, as today. | `[app]` |

### Several calendars and accounts (T6)

| ID | Requirement | Tag |
|---|---|---|
| REQ-ACC-01 | Live mode reads every Google account signed in to the Calendar window (indexes 0 to 5, `X-Goog-AuthUser`), stopping at the first index that answers 401/403 or repeats an address. Accounts are keyed by address, never by index. | `[acct]`, `[auto]` with fake answers |
| REQ-ACC-02 | Calendar lists are read every 30 minutes and when Settings & More opens; events of ticked calendars every 5 minutes (unchanged). One 429 stops the poll (LiveGuard unchanged). | `[auto]` |
| REQ-ACC-03 | Settings & More has a "Calendars and Accounts" section: per account its address and "Signed in · account N", under it each calendar with a tick, its colour dot and name. One tick means: shows in the menu bar and reminds (Notion Calendar works the same way, research `#32`). | `[app]` |
| REQ-ACC-04 | First time a calendar is seen: ticked if Google's own tick (`selected`) is on, except holidays (`#holiday@group.v.calendar.google.com`) and birthdays (`#contacts@group.v.calendar.google.com`), which start unticked. Later Google changes to `selected` do not override the person's choice. | `[auto]` |
| REQ-ACC-05 | Unticking a calendar removes its meetings from the menu bar title, the menu and reminders at once (from the data already loaded; open notices drop its rows), and its events are no longer read. Ticking it again shows them after the next read (a read is asked at once). | `[auto]` |
| REQ-ACC-06 | Calendar Desk never writes to Google (the ticks are local). | `[auto]` (no write calls in the code) |
| REQ-ACC-07 | Meetings of all accounts show in one list, sorted by start. With two or more accounts ticked, each menu row shows its calendar's colour dot and the account's short name (part before @) after the time; the notice and full-screen reminder always show calendar and address. With one account nothing changes in the menu. | `[auto]` |
| REQ-ACC-08 | Links carry the account: the event page uses `/calendar/u/<index>/`; a Google Meet Join adds `authuser=<address>`. | `[auto]` |
| REQ-ACC-09 | The same meeting on two ticked calendars (same uid and start) shows once and reminds once, labelled with the first account in Settings order. | `[auto]` |
| REQ-ACC-10 | "Add Google Account…" opens `accounts.google.com/AddSession?continue=https://calendar.google.com/calendar/` in the Calendar window, Google's own sign-in. Calendar Desk stores nothing new; the account appears after the next list read (asked when Settings regains focus). | `[app]`, `[acct]` |
| REQ-ACC-11 | An account that signs out disappears from the list and the menu on the next read; its ticks are kept for 30 days in case it comes back. | `[auto]` |
| REQ-ACC-12 | Tests: `NEXTCAL_ICS_FILES="path|Calendar|address|#rrggbb;…"` loads several ICS files as calendars of fake accounts (overrides live mode, like `NEXTCAL_ICS_FILE`). | `[auto]` |

## Edge cases

| Case | Behaviour | Req |
|---|---|---|
| Cancelled before the mark | No reminder | 11 |
| Cancelled while the notice is open | Notice (or row) closes after the read | 11, 12 |
| Moved to later | Old reminder dropped; new one at the new time | 11 |
| All-day event | Never reminds; still listed | Words |
| Declined | Never shown, never reminds (as today) | Words |
| Tentative / not answered | Reminds | Words |
| Focus time, out of office | Listed, never reminds | Words |
| No call link | Open Event instead of Join, "No call link" | 03, 31 |
| Two at once | One notice with rows; one full-screen card with "+1 more" | 09, 36 |
| Back-to-back | Next meeting reminded during the current one | 10 |
| Meeting already started when the app starts | Notice "started N min ago" if under 10 minutes and not acted on | 06, 52 |
| Mac asleep through the mark | Shown within 5 s of wake if the meeting has not ended | 52 |
| Lead time 10 min, meeting created 3 min before | Notice at once ("in 3 min") | 51 |
| Lead time changed while a notice is open | The open notice stays; the new time applies to the next marks | Settings |
| Time zone change | Plan rebuilt; times shown in the new zone | 51 |
| Menu bar item hidden (full bar, notch) | Notice and full-screen still work | 01 |
| Live paused (LiveGuard) | Reminders use the last data | 12 |
| Same meeting on two accounts | Once | ACC-09 |

## Test cases

`[auto]` cases run in `Tests/run.sh` through a new pure planner mode: `CalendarDesk --reminder-plan` with `NEXTCAL_ICS_FILES`,
`NEXTCAL_NOW` and a scripted clock prints each mark, what it shows and why (no window). Fixtures to add:
`Tests/fixtures/reminders.ics` (meetings at 10:00 with Meet, 10:00 with Zoom, 10:30 with no link, 11:00 declined, 11:30 focus time,
all-day, a cancelled instance, a moved instance) and `Tests/fixtures/account-b.ics`.

| Case | Checks | Try | Tag |
|---|---|---|---|
| CASE-REM-01 | Default lead time 2 min: notice at 09:58:00 for the 10:00 meeting; text "in 2 min" | T1 | auto |
| CASE-REM-02 | Each lead time Off/0/1/2/5/10 gives the right first mark | T4 | auto |
| CASE-REM-03 | Notice text with a call link (Join + service) and without (Open Event + "No call link") | T1 | auto |
| CASE-REM-04 | Countdown sequence 2 min → 1 min → now → started 1 min ago; closes at +10 min | T1 | auto |
| CASE-REM-05 | Two meetings at 10:00 → one notice, two rows, sorted | T1 | auto |
| CASE-REM-06 | Join / Open Event route (Meet in the Calendar app with `authuser`, Zoom in the browser) and mark acted on | T5 | auto |
| CASE-REM-07 | Dismiss → no notice or full-screen again for that key, also after a relaunch | T5 | auto |
| CASE-REM-08 | Cancelled, declined, focus time, all-day: no reminder | T5 | auto |
| CASE-REM-09 | Moved meeting: old mark dropped, new mark added | T5 | auto |
| CASE-REM-10 | Bar signal states at 09:59:00 (glow) and 10:00:00 (red · now), with the notice Off | T2 | auto |
| CASE-REM-11 | Click at minute 1 stops the glow, minute 0 still signals; click at minute 0 stops for good; auto-stop at +5 min | T2 | auto |
| CASE-REM-12 | Full-screen on: shows at 10:00 only, closes the notice; Return/Esc/S key table; 0.6 s guard | T3 | auto |
| CASE-REM-13 | Snooze shows once more 60 s later, without Snooze | T3 | auto |
| CASE-REM-14 | Settings change applies to the next mark without restart; survives relaunch; damaged file → defaults | T4 | auto |
| CASE-REM-15 | Sleep simulation: clock jumps from 09:50 to 10:03 → one notice "started 3 min ago", no full-screen (over 2 min) | T7 | auto |
| CASE-REM-16 | Clock jumps over a whole meeting → nothing | T7 | auto |
| CASE-REM-17 | Real timing: 5 marks on a test Mac, each logged time minus mark < 5 s; one after a real sleep and wake | T7 | app |
| CASE-REM-18 | CPU at rest under 1 % over 60 s (`top -l`), with and without a notice open | T7 | app |
| CASE-REM-19 | Look: notice light and dark, next to the early-look picture; full-screen light and dark on two screens | T1, T3 | app |
| CASE-REM-20 | Menu bar animation on the real bar; Reduce Motion steady | T2 | app |
| CASE-ACC-01 | Two fake accounts: one merged list, short names in rows, address in the notice | T6 | auto |
| CASE-ACC-02 | Untick a calendar → its meetings leave the menu and reminders at once | T6 | auto |
| CASE-ACC-03 | Holidays and birthdays start unticked; Google's tick respected otherwise | T6 | auto |
| CASE-ACC-04 | Same meeting on two accounts → one row, one reminder | T6 | auto |
| CASE-ACC-05 | Account discovery with fake answers (200, 200, 401) → 2 accounts; repeated address stops | T6 | auto |
| CASE-ACC-06 | Event page `/u/1/` for account 2's meeting | T6 | auto |
| CASE-ACC-07 | Real second account (throwaway test account, scratch profile): both read, labelled | T6 | acct |

## Not in this work

Snooze on the notice, several alerts per meeting, per-calendar reminder levels, custom sounds, writing ticks back to Google,
Microsoft or iCloud accounts, auto-join, reminders for all-day events.
