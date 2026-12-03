# Reminders and several accounts: what the code allows (feasibility)

Read on 2026-12-02 from `origin/ux1-staging` (3b3578b). Labels: `[Code]` seen in the code, `[Platform]` documented macOS behaviour,
`[Hypothesis]` not yet checked; job 2 must check it with a test account (never the owner's).

## 1. How live mode reads events today

- `[Code]` `BrowserSessionProvider.fetch` (`GoogleSession.swift`) copies `cookies.sqlite` of the Calendar app's Firefox profile,
  builds a `SAPISIDHASH` header and calls the web client's endpoint `clients6.google.com/calendar/v3/...` with the page's own
  public API key (found once in the page, kept in `web-api-key.txt`).
- `[Code]` It always sends `X-Goog-AuthUser: 0`: only the **first** signed-in Google account is read.
- `[Code]` It reads `users/me/calendarList` and then the events of every calendar whose Google flag `selected` is true (the
  tick in Google Calendar's own sidebar). Calendar Desk has no calendar choice of its own.
- `[Code]` Window: start of today to +3 days (`Loading.window()`), every 5 minutes (`RefreshGate.timerInterval = 300`),
  a manual refresh at most once a minute (`minimumGap = 60`), 5 s after wake (`didWakeNotification`), paused for an hour by
  `LiveGuard` after repeated failures or a 429.
- `[Code]` Already filtered out: cancelled events, `workingLocation`, events the person declined. Not filtered: `focusTime`,
  `outOfOffice` (they show in the menu; they must not remind).
- `[Code]` `Event` has no calendar id, calendar colour or account. `mergeEvents` removes duplicates by `uid|start`.
- `[Code]` The event page and the Calendar window always use `/calendar/u/0/` (`weekViewURL`).
- `[Code]` The menu bar title is refreshed every 20 s (`Timer 20 s → updateTitle`). Nothing fires at an exact second today.
- `[Code]` Settings are small files in `~/.config/manly-calendar` (`LiveSetting` writes `live-updates`). The Settings & More
  window is AppKit, a vertical `NSStackView` of 460 pt.

## 2. Several accounts: does Google's web endpoint give them?

- `[Platform]` Google's multi-login: when a person adds a second account in the same browser ("Add another account"), both
  sessions share the same cookie jar; each is addressed by an index, `authuser` (`/u/1/` in page addresses, the
  `X-Goog-AuthUser: 1` header in API calls). Google's own pages use this.
- `[Hypothesis]` Therefore the same cookies + `SAPISIDHASH` + `X-Goog-AuthUser: N` reads account N's calendar list and events,
  with the same API key. An index with no account answers 401 or 403.
- `[Code]` The account's address is the `id` of its primary calendar (`primary: true` in `calendarList`), which gives the label.
- **No new sign-in method is needed**: the person adds the account in the Calendar window, Google's own way
  (`accounts.google.com/AddSession`). Calendar Desk keeps reading cookies as today; nothing new is stored. See the card's
  `needs_you` for the options.
- Discovery: on each calendar-list read, try indexes 0, 1, 2 … until the first 401/403 or an address already seen (max 6).
  The order of indexes can change when the person signs out of one account: always key by address, never by index.
- Cost: today 1 list call + 1 events call per selected calendar per 5 minutes. With two accounts and ~5 ticked calendars:
  about 7 to 8 calls per 5 minutes. Proposed: read the calendar lists every 30 minutes (and on open of Settings), the events of
  ticked calendars every 5 minutes; one extra events read 60 s before each reminder (section 4). One 429 still stops the poll
  (LiveGuard unchanged).
- Links must carry the account by address (indexes change after a sign-out): the event page and the Calendar window get
  `authuser=<address>`, and a Google Meet link gets `authuser=<address>` so the call opens in the right account (otherwise Meet opens with account 0 and asks to switch). `[Hypothesis]` for Meet.
- The ICS fallback stays one address (no account). For tests: a new variable `NEXTCAL_ICS_FILES` lists several ICS files, each
  as a fake calendar of a fake account (`path|Calendar name|account@example.com|#colour`), so T6 is testable without Google.

## 3. Turning a calendar on or off

- Today: only Google's own `selected` tick, changed in Google Calendar's sidebar.
- Proposed: Calendar Desk keeps its own choice (`calendars.json`: address + calendar id → on/off) and never writes to Google
  (the app stays read-only). First time a calendar is seen: on if Google's `selected` is true, except calendars whose id ends with
  `#holiday@group.v.calendar.google.com` (e.g. `en.vietnamese#holiday@…`) or `#contacts@group.v.calendar.google.com`
  (Birthdays, `addressbook#contacts@…`), which start off. One tick = shows in the menu and reminds (owner's T6 wording).
- Events of a calendar that is off are not read at all (fewer calls).

## 4. Firing on time (T7: under 5 s off the mark, also after sleep)

- `[Platform]` Timers do not run while the Mac sleeps; after wake they fire late or at once. A menu bar app (`LSUIElement`) can
  be put in App Nap, and timers get tolerance (coalescing).
- Plan: a `ReminderClock` keeps the list of upcoming marks (lead time, minute 1, minute 0 of each meeting in the next 24 h) and
  one one-shot timer for the nearest mark (tolerance 0.5 s). It re-plans on: new events, a settings change, wake
  (`NSWorkspace.didWakeNotification`, at once, not after the 5 s poll delay), `screensDidWake`, `NSSystemClockDidChange`,
  `NSSystemTimeZoneDidChange`, and a check every 30 s as a safety net (cheap: compares dates, no drawing).
- From 15 s before a mark until it fires, hold `ProcessInfo.beginActivity(.userInitiatedAllowingIdleSystemSleep)` so App Nap
  cannot delay it; release right after. Cost: near zero.
- After wake: a mark that passed while asleep is shown at once if the meeting has not ended (the notice says "started 3 min
  ago"); marks of ended meetings are dropped. Cached events are used at once; the read after wake then corrects (a meeting
  cancelled meanwhile closes its notice).
- A cancelled or moved meeting: the extra read 60 s before the lead time catches most changes; if the read is refused (gate,
  pause, offline) the reminder still fires from the last data.

## 5. Showing it: Focus, full-screen apps, several screens

- `[Platform]` The notice is Calendar Desk's own window (`NSPanel`, non-activating, `.statusBar` level,
  `collectionBehavior [.canJoinAllSpaces, .fullScreenAuxiliary]`), not a system notification. So: no permission prompt, and
  Focus / Do Not Disturb do not hide it (they only filter system notifications). That is the point of the feature (missed
  banners are the top pain); it is written in Settings.
- It shows over full-screen apps and on every Space. It does not take the keyboard focus (typing continues).
- Several screens: `NSScreen.main` is the screen of *our* key window, so for an accessory app it is not the screen in use.
  Use the frontmost app's frontmost window (`CGWindowListCopyWindowInfo`, layer 0) or the mouse location. Top-right under the
  menu bar, 12 pt in. The full-screen reminder covers every screen; its card and keys are on the screen in use.
- `[Platform]` Screen sharing: the notice is a normal window, so it can show in a shared screen. Proposed: set
  `sharingType = .none` on the panels (macOS keeps them out of most capture). `[Hypothesis]` that Zoom, Meet and Teams honour it.
- Menu bar signal: a layer on the status item button with a Core Animation opacity loop (runs in the window server, no redraw
  timer). With Reduce Motion: a steady tint, no loop. It stops on `menuWillOpen`.
- Battery (T7, CPU at rest under 1 %): no timers faster than the 20 s title refresh except the one-shot reminder timer;
  the animation is Core Animation only and stops after 5 minutes on its own.

## 6. Risks

| # | Risk | Likelihood | Effect | Mitigation |
|---|---|---|---|---|
| R1 | `X-Goog-AuthUser: N` does not work the same way through `clients6` with the page key | Medium | **High**: no second account, T6 live fails | Check first in job 2 with a throwaway Google account in a scratch profile; fallback: read `calendar.google.com/calendar/u/N/` page key per account |
| R2 | Account indexes change after a sign-out | Medium | Wrong account label | Key everything by address; re-discover on every list read |
| R3 | More calls per 5 min → 429 and a one-hour pause | Low | No live data | Lists every 30 min; events only for ticked calendars; LiveGuard unchanged |
| R4 | App Nap or sleep delays the timer | Medium | Late reminder (T7 fails) | One-shot timer + activity assertion 15 s before + re-plan on wake |
| R5 | Notice shows during screen sharing (`sharingType = .none` may be ignored by ScreenCaptureKit on macOS 15+) | Medium | Embarrassing | Full screen falls back to the notice while the mic is in use; test with Meet and Zoom (CASE-REM-24); no promise in the UI |
| R6 | Full-screen reminder steals keys while typing | Medium | Lost keystrokes | It appears only at the start, ignores keys for the first 0.6 s, Return = Join only after that |
| R7 | A Meet link opens in the wrong account | High with 2 accounts | Wrong account in the call | `authuser=<address>` on Meet links |
| R8 | A cancel within the last 5 minutes still reminds | Medium (the 2-min default sits inside the 5-min poll) | False reminder | Extra read 60 s before; close the notice when the event disappears |
| R10 | Display asleep or screen locked while the Mac is awake | Medium | Reminder fires unseen | Hold marks; show on unlock (REQ-REM-54) |
| R11 | No public picture of Notion Calendar's notice | Certain | T1's side-by-side incomplete | Owner screenshot or accepted exception (card question) |
| R9 | The feature cannot be shown with real data (rules: no owner data) | Certain | Evidence uses fake ICS only | `NEXTCAL_ICS_FILES` and `NEXTCAL_NOW`; the 2-account live read is checked with a test account only |

## Go/no-go (job 2)

**Not run.** REQ-ACC-00 needs a Google sign-in with a throwaway account, and job 2 was not allowed to sign in to anything or to call
Google. So nothing in this section is verified against Google: it is code that follows the spec and degrades safely.

What the code does (`GoogleSession.swift`, `Accounts.swift`):

- Index 0 is read exactly as before (`X-Goog-AuthUser: 0`). The account address is the `id` of the calendarList entry with
  `primary: true`.
- Indexes 1 to 5 are tried with `X-Goog-AuthUser: N` through the same `clients6` call and the same page key, when the lists are
  read (every 30 minutes, or when Settings & More opens or regains focus). The search stops at the first answer that is not 200,
  has no primary address, or repeats an address (compared without case). Accounts are keyed by address, never by index.
- If index 1 does not answer 200 (the likely result if the header does not work this way), the app has one account and behaves as
  before. A 429 anywhere stops the poll as today (LiveGuard). A 401 or 403 on a later account's events means that account signed
  out: it is skipped and the lists are read again next time.
- Links add `authuser=<address>` only when two or more accounts are known, so a one-account app opens the same links as before.
- Tested without Google: `CalendarDesk --accounts-discover` with `NEXTCAL_FAKE_ACCOUNTS="200:a@example.com,200:b@example.org,401"`
  (case `acc-05-discovery`), and fake calendars with `NEXTCAL_ICS_FILES`.

What the owner can check with a throwaway Google account (never the real one), in a scratch Calendar profile:

1. Sign in to the throwaway account in the Calendar window, then add a second account (menu: Add Google Account…, or Google's own
   account chooser). Keep both signed in.
2. Run Calendar Desk against that profile (`NEXTCAL_PROFILE_DIR=<scratch profile>`), open Settings & More. Expected: two addresses
   under "Calendars and Accounts", each with its calendars. If only one shows, `X-Goog-AuthUser: 1` does not answer 200 through
   `clients6` with this key: the fallback in REQ-ACC-00 (page `calendar/u/1/r`, its own key) is needed.
3. Put a meeting with a Google Meet link on the second account and click Join in the menu. Expected: the Meet page opens in the
   second account (the address is in `authuser=`). If it opens in the first, `authuser=<address>` is not honoured and the link
   form must change (try `authuser=<index>` for that one link only).
4. Sign out of the second account in the Calendar window, wait for the next read (or reopen Settings). Expected: it leaves the
   list and the menu; `calendars.json` in the settings folder still holds its ticks.
