# Meeting reminders and several calendars and accounts: specification

**Status:** Draft for build (job 2), 2026-12-02, revised after the independent reviews (rounds 1 and 2) · **Why:** [discovery](research/discovery-reminders-accounts.md) ·
**Can it be done:** [feasibility](research/feasibility-reminders-accounts.md) · **Pictures:** `--reminder-preview` (early look)

The owner's brief: a small notice before each meeting (default 2 minutes; 0, 1, 5, 10 minutes or off), Notion Calendar's idea
but more like a native Mac app; a menu bar signal at minutes 1 and 0 that stops on a click, also when the notice is off; an
full-screen reminder like In Your Face (on by default, can be turned off); several Google calendars and accounts.

## Words used here

- **Meeting**: a timed event (not all-day) on a ticked calendar that the person has not declined, and whose Google type is not
  `focusTime`, `outOfOffice` or `workingLocation`. Only meetings remind. Tentative and not-yet-answered invites are meetings.
- **Lead time**: the "Remind me" setting: Off, When it starts (0), 1, 2 (default), 5 or 10 minutes before.
- **Mark**: a moment a reminder acts: the lead time, minute 1 (60 s before start) and minute 0 (the start).
- **Meeting key**: `event uid | start` (a moved meeting has a new key). The account is a label only, so a Dismiss holds even if the meeting's chosen account changes (REQ-ACC-09).
- **Acted on**: the person clicked Join, Dismiss or Open Event for that meeting key (in the notice, the full-screen reminder or
  the menu).
- **Tags**: `[auto]` checked by `apps/macos/Tests/run.sh` with fake ICS data and a fake clock; `[app]` checked in the real app with fake
  ICS data on a test Mac; `[acct]` needs a throwaway Google test account (never the owner's).

## Settings and defaults (Settings & More)

| Setting | Values | Default | Stored |
|---|---|---|---|
| Remind me | Off, When it starts, 1, 2, 5, 10 minutes before | 2 minutes before | `~/.config/manly-calendar/reminders.json` |
| Animate the menu bar 1 minute before and at the start | on/off | on | same file |
| Cover the screen when a meeting starts | on/off | **on** | same file (`coverScreen`, read only when `coverScreenChosen` is true) |
| Sound | No sound, Glass, Ping, Tink (system sounds, played once with the notice) | No sound | same file |
| Calendars (per account, per calendar) | ticked / not | Google's own tick, except holidays and birthdays: off | `calendars.json` |

Changes apply at once, to the next mark (no restart). The files survive a relaunch. A missing or damaged file means defaults. The full-screen reminder is on unless the person turned it off: `coverScreenChosen: true` is saved only when the person changes that toggle in Settings, and `coverScreen` is read only then, so a file written by an older build (which saved `coverScreen: false` with any reminder setting) does not switch it off. Known cost: someone who deliberately turned it off in a test build before 3 Dec 2026 gets it back on once and turns it off again in Settings (the old files cannot tell a choice from the default).

## Requirements

### Notice (T1, T5)

| ID | Requirement | Tag |
|---|---|---|
| REQ-REM-01 | At the lead time before a meeting a notice appears in the top-right corner of the screen in use, 12 pt under the menu bar and 12 pt from the edge, 360 pt wide, above other windows, on every Space and over full-screen apps. It does not take the keyboard focus. | `[app]` |
| REQ-REM-02 | Look: the system material (`NSVisualEffectView`, `.popover`, behind-window), corner radius 16, a 0.5 pt hairline, the system shadow; system font: title 13 pt semibold, details 11 pt secondary; follows light and dark mode; a 4 pt bar in the calendar's colour at the left. The corners are clean: the material is rounded with a mask image (a layer corner radius does not clip a behind-window material), the window stays non-opaque and its shadow is recomputed after every change, so nothing but the desktop shows outside the rounded corners, in light and dark. | `[app]` |
| REQ-REM-03 | Content per meeting row: title (one line, "…"), "start – end · calendar · account address", a countdown pill on every row ("in 2 min", "in 1 min", "now", "started 3 min ago"; minutes rounded up, so 09:58:40 for 10:00 reads "in 2 min"), and **Join** (accent, video symbol) with the call service name ("Google Meet", "Zoom" …; every provider of `callProviders` in Links.swift: Meet, Zoom, Teams including Teams for government, Webex, Whereby, GoTo Meeting, Slack Huddle, Jitsi Meet, Amazon Chime, RingCentral, BlueJeans, Discord, Skype, FaceTime; shapes in docs/research/call-links.md; a document link is never a call), or without a call link **Open Event** and "No call link". One meeting: **Dismiss** on the row's button line. Several: a footer with **Dismiss All**. No separate × button (Dismiss is the one way to close). | `[auto]` text, `[app]` look |
| REQ-REM-04 | Join opens the call with the existing routing (REQ-BROWSE-06) and, for Google Meet, the meeting's account (REQ-ACC-08). Open Event opens the event page in the Calendar window (REQ-BROWSE-01, account-aware). Both count as acted on for that meeting and stop its menu bar signal. They remove only their own row: the notice closes when no row is left. A click on the row itself (title, details, colour bar, empty space; not the buttons) opens the event in the Calendar window by the same route as a menu row (`reminderOpen(e, join: false)`); it does not count as acted on and the notice stays. For VoiceOver the row has a "Show details" action (Actions menu); a faint hover highlight shows it can be clicked. A click on the service name next to Join ("Google Meet") counts as the row, not as Join. `--reminder-plan` step: `notice details N`. | `[auto]` route, `[app]` |
| REQ-REM-05 | The countdown updates each minute on the minute (not every second); at minute 0 the pill turns red and reads "now". | `[auto]` |
| REQ-REM-06 | The notice stays until acted on, or until 10 minutes after the start, then closes by itself. Dismiss closes it and ends **every** reminder for that meeting key: no notice, no menu bar signal, no full-screen reminder again, also after a relaunch (the acted-on list is kept for 24 h in `reminders-state.json`). This follows Try line T5 ("Đóng không nhắc lại cùng cuộc họp"); Settings says it in one line. | `[auto]` |
| REQ-REM-07 | Lead time "Off": no notice. "When it starts": the notice appears at minute 0. | `[auto]` |
| REQ-REM-08 | Sound: if chosen, played once when the notice appears; never on a countdown update. | `[auto]` |
| REQ-REM-09 | Meetings whose marks fall in the same minute share one notice, one row each (sorted by start, then title), each with its own Join; Dismiss All in the footer closes all. More than 3: 3 rows and "+N more · open the menu". A notice that is already open gets the new meeting as a row (no second window). | `[auto]` grouping, `[app]` |
| REQ-REM-10 | A meeting that starts while another is running still gets its notice (back-to-back calls). | `[auto]` |
| REQ-REM-11 | A meeting that was cancelled, declined, moved to another time, or whose calendar was unticked, closes its notice (or drops its row) within 5 s of the read that sees it. A moved meeting is reminded again for its new time. | `[auto]` |
| REQ-REM-12 | The app asks for one extra read 60 s before each lead-time mark, and again 45 s before minute 0 (the start) when the menu bar signal or the full-screen reminder is on (each goes through the refresh gate and LiveGuard; if refused, the last data is used). | `[auto]` |

### Menu bar signal (T2)

| ID | Requirement | Tag |
|---|---|---|
| REQ-REM-20 | Setting on: from minute 1 until the start the menu bar item has a soft accent-tinted capsule behind it that breathes (opacity 12 % → 32 % → 12 %, 2 s cycle, ease-in-out). | `[app]` |
| REQ-REM-21 | The signal runs whether the notice is on or off (owner's rule). | `[auto]` |
| REQ-REM-28 | While the signal runs, the title shows the signalled meeting ("Next title in 1m"), even if another meeting is running. Two or more starting together: "First title +1 · now". One click stops the signal for every signalled meeting. | `[auto]` |
| REQ-REM-22 | At minute 0 the capsule turns red with white text "Title · now", breathes between 78 % and 100 % for 60 s (3 s cycle), then stays steady red. | `[auto]` text, `[app]` look |
| REQ-REM-23 | A click on the menu bar item stops the signal at once (on `menuWillOpen`) and for good for that meeting: a click during minute 1 also cancels the minute-0 red (owner's words: "cancel animation sau khi user ấn vào menu bar"). The click does not dismiss the notice or the full-screen reminder. After the click the title is the usual one (REQ-BROWSE: "Title in 1m", or "▸ Title · 30m left" once it runs). | `[auto]` |
| REQ-REM-24 | Without a click the signal stops by itself 5 minutes after the start, or when the meeting is acted on, cancelled or moved. | `[auto]` |
| REQ-REM-25 | Reduce Motion on: no breathing; a steady capsule with a 1 pt accent outline (minute 1) or steady red (minute 0). | `[app]` |
| REQ-REM-27 | The menu bar item may be hidden (full bar, notch, full-screen apps hide the bar): the notice and full-screen reminder never depend on it. | `[app]` |
| REQ-REM-26 | The animation is Core Animation on the status button's layer (no redraw timer). VoiceOver label adds "starting in 1 minute" / "starting now". | `[app]` |

### Full-screen reminder (T3, T5)

| ID | Requirement | Tag |
|---|---|---|
| REQ-REM-30 | Setting on: at minute 0 of a meeting not yet acted on, a full-screen reminder covers every screen (the desktop blurred and dimmed by 55 % in light mode, 72 % in dark: the coordinator asked for a truly in-your-face reminder); the card is on the screen in use (REQ-REM-42). It shows over full-screen apps and on every Space. Exception (sub-checkbox "Not while my microphone is in use", on by default): while the default input is running (`kAudioDevicePropertyDeviceIsRunningSomewhere`), the person is probably in a call or presenting, so the notice is shown instead, and the reason is written to the log. Apps that keep the microphone open all the time (Krisp, dictation) would block it: the person can untick the sub-checkbox. T3 evidence is taken with the microphone idle. With Reduce Transparency the blur is a solid window-background colour (the same dim on top); with Reduce Motion the reminder appears at once, otherwise it fades in over 0.25 s. | `[app]` |
| REQ-REM-31 | Card: "STARTING NOW" with a red dot, the title (64 pt bold on a 1512 pt wide screen, scaled up on wider ones, up to 2 lines; the card is 70 % of the screen wide), "start – end · calendar · account", **Join <service>** (accent, ↩) or **Open Event** (↩) without a call link, **Dismiss** (esc), and a borderless **Snooze 1 minute** button with an S keycap. Light and dark. The type scales with the screen: `max(1, min(width / 1512, height / 982))`, so an ultrawide screen (3440 × 1440) does not grow the type past its height. Three meetings plus "+2 more" fit a 1280 × 800 screen (no clipping, the card inside the screen with margin; picture `fullscreen-more-1280x800` of `--reminder-preview`). A quiet **Settings** button (gear symbol, "Settings", a "," keycap, about 17 pt, secondary colour, never competing with Join) sits in the card's top-right corner on the line of the "STARTING NOW" header, which stays centred. At the bottom of the card's screen, about 28 pt from the edge and outside the card, one line "Powered by Manly Beach Labs  Website · X · GitHub" (12 pt, white at about 55 %, the links brighter, underline and pointing hand on hover, never taking keyboard focus); the links are the `reminder` links of docs/marketing.md. | `[app]` |
| REQ-REM-32 | Keys: Return = Join (or Open Event) of the first meeting, 2 and 3 = Join of the second and third, Esc = Dismiss (All), S = Snooze. Keys are ignored for the first 0.6 s so a word being typed does not hit a button. Clicking the dimmed area does nothing. The reminder takes the keyboard; after Dismiss or Snooze the app that was in front before is brought back. "," = Settings (also the Settings button): the full screen closes, its meetings move to the corner notice (not dismissed: Join is still there) and Settings & More opens in front at the Reminders section (the section is tinted for a moment: held 0.5 s, then fading over 1 s; a steady 1.5 s tint with Reduce Motion; the "Cover the screen" checkbox gets the focus when the Mac allows keyboard focus on checkboxes); moving to the notice plays no sound and writes no "shown" log line (it is the person's own click). A meeting moved this way is not shown full screen again in the same run; after a relaunch within 2 minutes of its start it can be (the choice is kept in memory only); the keyboard is not given back to the previous app. A click on a "Powered by" link does the same (the meetings move to the notice, the page opens in the browser, which is in front). "," does not clash with Return, Esc, S, 2, 3. | `[auto]` key table, `[app]` |
| REQ-REM-33 | Meetings that start in the same minute are one alert (owner, 4 Dec 2026: "dismiss in full screen, then the side notice and the red top menu should discard by themselves"). Join on the card opens the right call (as REQ-REM-04) for the meeting clicked and ends the whole alert; Dismiss (All) ends the whole alert. "The whole alert": every meeting of that minute, also the ones beyond the card's three, on every surface at once (card, notice, menu bar signal), and the same meeting keys never show again, also after a relaunch. A meeting of another minute keeps its own reminder. | `[auto]`, `[app]` |
| REQ-REM-34 | Snooze closes it and shows it once more 60 s later (only once per meeting; the second time has no Snooze). During the snooze the alert is quiet everywhere: no notice row and no menu bar signal for its meetings; the signal comes back with the card. | `[auto]` |
| REQ-REM-35 | If the notice is open when the full-screen reminder shows, the notice closes (one reminder at a time). | `[auto]` |
| REQ-REM-36 | Meetings starting together: one card that lists up to 3 of them ("2 MEETINGS STARTING NOW"), each with its own Join, and one Dismiss All; never two full-screen windows. One card holds one minute: a meeting of a later minute gets its own card once this one is gone. More than 3 in the minute: the card says "+N more in the menu" (text only: a menu would open under the card); Dismiss All, Join and Snooze apply to them too (REQ-REM-33). | `[auto]` |
| REQ-REM-37 | It closes by itself 10 minutes after the start. | `[auto]` |

### Showing it everywhere (T1, T3)

| ID | Requirement | Tag |
|---|---|---|
| REQ-REM-40 | Notice and full-screen are Calendar Desk's own windows, not system notifications: no permission prompt; they show during Focus and Do Not Disturb. Settings says so in one line. The notice sits in the corner where system banners appear and can cover one for a moment (known limit). | `[app]` |
| REQ-REM-41 | Panels: `NSPanel`, non-activating (notice), `collectionBehavior [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]`, level `.statusBar` (notice) and above `.screenSaver` −1 (full-screen). | `[app]` |
| REQ-REM-42 | Several screens: the notice goes on the screen of the frontmost app's frontmost window (from `CGWindowListCopyWindowInfo`, layer 0, owner = frontmost app), else the screen under the mouse. Not `NSScreen.main`: for an accessory app that is the screen of its own key window. A screen plugged or unplugged while it is open moves it to the screen in use. | `[app]` |
| REQ-REM-43 | Screen sharing: both panels set `sharingType = .none`. Whether call apps honour it (macOS 15+ ScreenCaptureKit may not) is **unverified**; the UI makes no promise about sharing until CASE-REM-24 has passed. The microphone rule of REQ-REM-30 keeps the full-screen reminder off calls. | `[app]` |

### On time (T7)

| ID | Requirement | Tag |
|---|---|---|
| REQ-REM-50 | Each mark acts less than 5 s after its time while the Mac is awake (one-shot timer for the nearest mark, tolerance 0.5 s, an activity assertion from 15 s before the mark until it fires). | `[auto]` planner, `[app]` timing |
| REQ-REM-51 | The plan is rebuilt on: new events, a settings change, wake, screens waking, a clock or time-zone change; and every 30 s as a safety net. | `[auto]` |
| REQ-REM-52 | After wake (system wake, display wake, or screen unlock: `screensDidWake`, `com.apple.screenIsUnlocked`), within 5 s: a mark that passed while asleep shows its notice (with "started N min ago" if past the start) if the meeting has not ended and was not acted on; only the latest mark of a meeting acts (no burst of old reminders); the full-screen reminder shows only if the start passed less than 2 minutes ago. Meetings that ended are never reminded. | `[auto]` |
| REQ-REM-55 | At launch the app treats the moment like a wake: the REQ-REM-52 rules apply (notice for a meeting started under 10 min ago and not acted on; full-screen only if the start passed under 2 min ago). | `[auto]` |
| REQ-REM-54 | While the display sleeps or the screen is locked, marks are held (not shown, no sound) and handled as in REQ-REM-52 on wake or unlock. | `[auto]` |
| REQ-REM-53 | At rest (no mark within 15 s, no animation) the app uses under 1 % CPU on average over 60 s, as today. | `[app]` |

### Several calendars and accounts (T6)

| ID | Requirement | Tag |
|---|---|---|
| REQ-ACC-00 | **First build step, go/no-go:** with a throwaway Google test account added to a scratch Calendar profile, check that `X-Goog-AuthUser: 1` through `clients6` with the page key returns the second account's list and events, and how a Meet link opens for account 2 (`authuser=`). If it fails, fallback: open `calendar.google.com/calendar/u/1/r` with the same cookies, take that page's key, and call with it; if that fails too, T6 is limited to several calendars of one account and the owner is told. REQ-ACC-01 and 08 are pending this check. | `[acct]` |
| REQ-ACC-01 | Live mode reads every Google account signed in to the Calendar window (indexes 0 to 5, `X-Goog-AuthUser`), stopping at the first index that answers 401/403 or repeats an address. Accounts are keyed by address, never by index. | `[acct]`, `[auto]` with fake answers |
| REQ-ACC-02 | Calendar lists are read every 30 minutes and when Settings & More opens; events of ticked calendars every 5 minutes (unchanged). One 429 stops the poll (LiveGuard unchanged). | `[auto]` |
| REQ-ACC-03 | Settings & More has a "Calendars and Accounts" section: per account its address and "Signed in", under it each calendar with a tick, its colour dot and name. The list sits in a scroll view of at most 320 pt; an account with more than 8 calendars starts folded. One tick means: shows in the menu bar and reminds (Notion Calendar works the same way, research `#32`). | `[app]` |
| REQ-ACC-04 | First time a calendar is seen: ticked if Google's own tick (`selected`) is on, except holidays (id **ends with** `#holiday@group.v.calendar.google.com`, e.g. `en.vietnamese#holiday@group.v.calendar.google.com`) and birthdays (id ends with `#contacts@group.v.calendar.google.com`, e.g. `addressbook#contacts@group.v.calendar.google.com`), which start unticked. Later Google changes to `selected` do not override the person's choice. | `[auto]` |
| REQ-ACC-05 | Unticking a calendar removes its meetings (a meeting that is also on another ticked calendar stays) from the menu bar title, the menu and reminders at once (from the data already loaded; open notices drop its rows), and its events are no longer read. Ticking it again shows them after the next read (a read is asked at once). | `[auto]` |
| REQ-ACC-06 | Calendar Desk never writes to Google (the ticks are local). | `[auto]` (no write calls in the code) |
| REQ-ACC-07 | Meetings of all accounts show in one list, sorted by start. With two or more accounts ticked, each menu row shows its calendar's colour dot and the account's short name (part before @; the full address when two accounts share it) after the time; the notice and full-screen reminder always show calendar and address. With one account nothing changes in the menu. | `[auto]` |
| REQ-ACC-08 | Links carry the account by address, not by index (indexes change after a sign-out): event pages and the Calendar window add `authuser=<address>`; a Google Meet Join adds `authuser=<address>`. Pending REQ-ACC-00. | `[auto]` |
| REQ-ACC-09 | The same meeting on two ticked calendars (same uid and start) shows once and reminds once. Its account is the one where the person's own attendee entry has accepted (then tentative, then not answered; declined never), the organizer's account on a tie, then the first in Settings order. Join and labels use that account. | `[auto]` |
| REQ-ACC-10 | Pending the owner's answer in the card (default: this way). "Add Google Account…" opens `accounts.google.com/AddSession?continue=https://calendar.google.com/calendar/` in the Calendar window, Google's own sign-in. Calendar Desk stores nothing new; the account appears after the next list read (asked when Settings regains focus). | `[app]`, `[acct]` |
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
| Two at once | One notice with rows; one full-screen card listing up to 3, a Join each; "+N more" above 3 | 09, 36 |
| Back-to-back | Next meeting reminded during the current one | 10 |
| Meeting already started when the app starts | As after a wake: notice if started under 10 min ago; full-screen only under 2 min | 55 |
| Mac asleep through the mark | Shown within 5 s of wake if the meeting has not ended | 52 |
| Lead time 10 min, meeting created 3 min before | Notice at once ("in 3 min") | 51 |
| Lead time changed while a notice is open | The open notice stays; the new time applies to the next marks | Settings |
| Lead time made longer (2 → 10) with a meeting 6 min away | Notice at once ("in 6 min") | 51 |
| Lead time set to Off while a notice is open | The open notice closes | Settings |
| Full-screen turned on after minute 0 | No full-screen for meetings already started | 30 |
| Display asleep or screen locked at the mark | Held, shown on wake or unlock (REQ-REM-52 rules) | 54 |
| Microphone in use at minute 0 | Notice instead of full screen | 30 |
| Join row 1 of a two-row notice | Row 2 stays | 04 |
| Time zone change | Plan rebuilt; times shown in the new zone | 51 |
| Menu bar item hidden (full bar, notch) | Notice and full-screen still work | 01 |
| Live paused (LiveGuard) | Reminders use the last data | 12 |
| Same meeting on two accounts | Once, with the accepted account | ACC-09 |

## Test cases

`[auto]` cases run in `apps/macos/Tests/run.sh` through a new pure planner mode: `CalendarDesk --reminder-plan` with `NEXTCAL_ICS_FILES`,
`NEXTCAL_NOW` and a scripted clock prints each mark, what it shows and why (no window). Fixtures to add:
`shared/tests/fixtures/reminders.ics` (meetings at 10:00 with Meet, 10:00 with Zoom, 10:30 with no link, 11:00 declined, 11:30 focus time,
all-day, a cancelled instance, a moved instance) and `shared/tests/fixtures/account-b.ics`.

| Case | Checks | Try | Tag |
|---|---|---|---|
| CASE-REM-01 | Default lead time 2 min: notice at 09:58:00 for the 10:00 meeting; text "in 2 min" | T1 | auto |
| CASE-REM-02 | Each lead time Off/0/1/2/5/10 gives the right first mark | T4 | auto |
| CASE-REM-03 | Notice text with a call link (Join + service) and without (Open Event + "No call link") | T1 | auto |
| CASE-REM-04 | Countdown sequence 2 min → 1 min → now → started 1 min ago; closes at +10 min | T1 | auto |
| CASE-REM-05 | Two meetings at 10:00 → one notice, two rows, sorted, a pill each, Dismiss All; Join row 1 → row 2 stays | T1, T5 | auto |
| CASE-REM-06 | Join / Open Event route (Meet in the Calendar app with `authuser`, Zoom in the browser) and mark acted on | T5 | auto |
| CASE-REM-07 | Dismiss → no notice or full-screen again for that key, also after a relaunch | T5 | auto |
| CASE-REM-08 | Cancelled, declined, focus time, all-day: no reminder | T5 | auto |
| CASE-REM-09 | Moved meeting: old mark dropped, new mark added | T5 | auto |
| CASE-REM-10 | Bar signal states at 09:59:00 (glow) and 10:00:00 (red · now), with the notice Off | T2 | auto |
| CASE-REM-11 | Click at minute 1 stops the glow and no red follows at minute 0; click at minute 0 stops it; no click: red breathes 60 s then steady, stops at +5 min | T2 | auto |
| CASE-REM-12 | Full-screen on: shows at 10:00 only, closes the notice; Return/2/3/Esc/S key table; 0.6 s guard; two at once → one card with 2 Joins | T3 | auto |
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
| CASE-ACC-03 | Holidays (`en.vietnamese#holiday@…`) and birthdays (`addressbook#contacts@…`) start unticked; Google's tick respected otherwise | T6 | auto |
| CASE-ACC-04 | Same meeting on two accounts → one row, one reminder | T6 | auto |
| CASE-ACC-05 | Account discovery with fake answers (200, 200, 401) → 2 accounts; repeated address stops | T6 | auto |
| CASE-ACC-06 | Event page and Meet Join of account 2's meeting carry `authuser=<address>` (no `/u/<index>/`) | T6 | auto |
| CASE-ACC-07 | Real second account (throwaway test account, scratch profile): both read, labelled (REQ-ACC-00, first build step) | T6 | acct |
| CASE-ACC-08 | Same meeting accepted on account B, not answered on A → shown and joined as B | T6 | auto |
| CASE-ACC-09 | Re-tick a calendar → a read is asked at once; signed-out account → gone from the menu, ticks kept | T6 | auto |
| CASE-ACC-10 | Add Google Account opens the AddSession page in the Calendar window (open log) | T6 | auto |
| CASE-ACC-11 | Two accounts with the same short name → full addresses in rows | T6 | auto |
| CASE-REM-21 | Sound: played once when the notice appears, never on countdown updates; none by default | T1 | auto |
| CASE-REM-22 | Back-to-back: 10:30 meeting reminded at 10:28 while the 10:00 one runs | T1 | auto |
| CASE-REM-23 | Full-screen closes by itself at +10 min; mic in use at 10:00 → notice instead; Dismiss on the early notice → no full-screen | T3, T5 | auto |
| CASE-REM-24 | Screen sharing: share the screen in Google Meet (Firefox) and Zoom on a test Mac, fire the notice and full-screen; record what the viewer sees | T1, T3 | app |
| CASE-REM-25 | Focus and Do Not Disturb on: notice and full-screen still show | T1, T3 | app |
| CASE-REM-26 | Two screens: notice on the screen of the front window; unplug while open → moves | T1 | app |
| CASE-REM-27 | Display sleep and lock: mark held, shown on unlock with the REQ-REM-52 rules | T7 | auto, app |
| CASE-REM-28 | Join on the real full-screen reminder opens the right call; previous app back after Dismiss | T5 | app |
| CASE-REM-29 | Cancelled after the lead mark (at 09:59:00) → the read at 09:59:15 removes it: no red, no full-screen at 10:00 | T5 | auto |
| CASE-REM-31 | Dismiss, then the meeting's chosen account changes (accepted on the other account) → no reminder again | T5 | auto |
| CASE-REM-32 | Launch at 10:01 with a 10:00 meeting → notice "started 1 min ago" and full-screen (if on); launch at 10:03 → notice only | T5, T7 | auto |
| CASE-REM-33 | Bar title during a running meeting at 10:29 shows the 10:30 meeting; two at 10:00 → "Title +1 · now"; one click stops both | T2 | auto |
| CASE-REM-34 | Mic sub-checkbox off → full-screen shows even with the mic in use; on → notice, reason logged | T3 | auto |
| CASE-REM-30 | Lead-time edge rows: 2 → 10 with meeting 6 min away; Off with notice open; full-screen on after start | T4 | auto |
| CASE-REM-04b | A click on a notice row (not a button) opens the event's details by the menu row's route; not acted on, the notice stays | T1 | auto, app |
| CASE-REM-14b | Full screen ON with no file and with an older file that says `coverScreen: false` without `coverScreenChosen`; a real choice (off) is kept | T3, T4 | auto |
| CASE-REM-30b | "," (and the Settings button) on the full screen: the meetings move to the notice (not dismissed), Settings & More opens at Reminders | T3 | auto, app |
| CASE-REM-02c | `--notice-corner-check`: the notice window (1 and 2 meetings) is not opaque, its background is clear, the material is rounded by its mask (transparent outside the 16 pt continuous corner at 1x and 2x), and the notice's own drawing leaves the corners empty | T1 | auto |
| CASE-REM-36 | Five meetings at 14:00 with the full screen off: one notice with three rows, "+2 more · open the menu" and one Dismiss All; the bar says "Meeting A +4 · now" | T1, T2 | auto |
| CASE-REM-50 | Each mark writes one log line: what showed (notice, glow, full, red), a short meeting key (never the title), the mark, when it showed and how late | T7 | auto |
| CASE-ACC-12 | One account: the menu is exactly as before accounts existed (no colour dot, no short name) | T6 | auto |
| CASE-ACC-13 | No request in the code writes to Google (no POST, PUT, PATCH, DELETE, body or upload); ticks live only in Calendar Desk's settings | T6 | auto |
| CASE-ACC-14 | Google does not answer for the second account (429 or no answer) → one account, as before | T6 | auto |
| CASE-ACC-15 | The Calendars and Accounts section: own words within 25, no path, nothing cut off | T6 | auto |

### Traceability (Try line → requirements → cases)

| Try | Requirements | Cases |
|---|---|---|
| T1 notice, look | REM-01..03, 05, 08..11, 40..42, 52 | REM-01, 03..05, 19, 21, 22, 24..26 |
| T2 menu bar | REM-20..28 | REM-10, 11, 20, 33 |
| T3 full screen | REM-30..37, 41..43 | REM-12, 13, 19, 23..25, 34 |
| T4 settings | Settings table, REM-07, 51 | REM-02, 14, 30 |
| T5 join, dismiss, cancel | REM-04, 06, 11, 12, 33, 55 | REM-06..09, 23, 28, 29, 31, 32 |
| T6 calendars, accounts | ACC-00..12 | ACC-01..11 |
| T7 on time, battery | REM-50..55 | REM-15..18, 27, 32 |

The Notion Calendar side-by-side of T1 needs a picture of Notion's notice that we do not have (no public screenshot found); see the card's question.

## Not in this work

Snooze on the notice, several alerts per meeting, per-calendar reminder levels, custom sounds, writing ticks back to Google,
Microsoft or iCloud accounts, auto-join, reminders for all-day events.
