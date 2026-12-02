# Reminders and several accounts: who, what job, which pains

Product-atlas stages: research → personas and jobs → moments → ranked pains. Written 2026-12-02.
Evidence: [raw-notes-reminders-accounts.md](raw-notes-reminders-accounts.md) (numbered items, cited here as `#n`).
Code limits: [feasibility-reminders-accounts.md](feasibility-reminders-accounts.md).
Labels: `[Source]` backed by a linked item, `[Hypothesis]` our inference. Evidence gaps: Reddit could not be read (blocked for the
search tool); Apple Discussions threads were not readable; many quotes come from makers of competing apps (vendor voice),
which shows what they sell against, not how many people feel it.

## Personas (from observed behaviour, not interviews)

### P1 · Deep-work maker
Engineer, designer or writer who works in full-screen apps and has meetings a few times a day. (Focus mode use is `[Hypothesis]`; Focus hiding Calendar notices is `#7`.)
- Tunes banners out: "No matter how many notifications popped up, he'd keep coding right through them" `#9`; "those tiny banners
  never work when you're deep in focus" `#11`; "I kept missing meetings during deep work" `#13` (vendor). `[Source]`
- Lives in full-screen apps, so the menu bar is hidden: "I spend my time in fullscreen apps. The menubar is never visible." `#16` `[Source]`
- Wants something that cannot be ignored, but not during a screen share `#83`; snoozes often `#77`. `[Source]`
- Includes people with ADHD, who are a core audience of full-screen reminders `#48`. `[Source]`

### P2 · Back-to-back juggler with two Google accounts
Manager, founder or consultant: a work account and a personal one (or a client's), shared team calendars, many overlapping invites.
- Two meetings at once give one banner `#35`, or two full-screen alerts on top of each other `#36`; wants "one alert that lists every
  overlapping meeting, each with its own Join button, plus one Dismiss" `#37`. `[Source]`
- Clutter: birthdays and holidays repeated across accounts `#55` `#56`; wants to hide some calendars and keep others `#57` `#60`. `[Source]`
- Wrong things remind: a personal "Lunch" block `#39`, focus-time blocks `#68`; asks for per-calendar control `#50` `#69`. `[Source]`
- Joins from the wrong Google account when Meet opens with the default account. `[Hypothesis]` (no first-hand quote found; risk R7).

### P3 · (secondary) Calendar Desk's current user
Already uses Calendar Desk because Google Calendar in a browser tab is easy to lose. Google's own notices need the tab open and a
browser permission `#1` `#2`, and stop during screen mirroring `#3`. `[Source]` Calendar Desk is always running, so it can own <!-- claim-ok -->
the reminder. `[Hypothesis]`

## Jobs to be done

- **J1** When a meeting is about to start and I am deep in other work, make sure I notice it in time, so I arrive on time without
  watching the clock.
- **J2** When it is time, get me into the right call in one action (right link, right Google account).
- **J3** When two meetings collide or follow each other, show me both and let me pick, without a pile of alerts.
- **J4** When I have work and personal calendars, show me one day with the meetings that matter, and say whose they are.
- **J5** When I am presenting or sharing my screen, don't embarrass me. `#83`
- **J6** Don't remind me of things that are not meetings for me (declined, focus blocks, all-day, cancelled). `#39` `#68`

## Moments that matter

| Moment | What happens today | What must happen | Feature |
|---|---|---|---|
| 2 minutes before | Nothing from Calendar Desk; the menu bar says "in 2m" (if visible) | A calm notice in the corner with Join | Notice (REQ-REM-01..08) |
| 1 minute before | Same | The menu bar glows softly | Menu bar signal (REQ-REM-20..25) |
| At the start | Same | Notice turns "now"; bar turns red; optional full-screen | REQ-REM-05, 22, 30..37 |
| Running late (1 to 10 min after start) | Nothing | Notice stays with "started 3 min ago" until Join or Dismiss | REQ-REM-06 |
| Back-to-back calls | The next meeting only shows in the bar after the current one | Notice for the next meeting appears even while in a call | REQ-REM-09 |
| Two at once | One banner hides another `#4` `#35` | One notice, one row per meeting, each with Join | REQ-REM-09, 36 |
| Focus / Do Not Disturb on | System notices are held back `#7` | Our own window still shows | REQ-REM-40 |
| Full-screen app / second screen | Menu bar hidden `#16`; alert on the wrong display `#17` `#18` | Notice over full-screen apps, on the screen in use | REQ-REM-41, 42 |
| Screen sharing | Risk of showing private titles `#83`; In Your Face says it cannot detect sharing `#47` | Full screen falls back to the notice while the microphone is in use; capture exclusion tried but unverified | REQ-REM-30, 43 |
| Sleep and wake | Timers stop while asleep | A due reminder appears right after wake; ended meetings never | REQ-REM-50..53 |
| Two accounts | Only account 1 is read | Both accounts, one list, account shown | REQ-ACC-01..12 |

## Top pains, ranked

Ranked by how many independent sources show it and how much it costs (a missed meeting > clutter).

1. **Banners vanish or are ignored during deep work.** 4 independent sources (`#6` `#9` `#11` `#19`) and 3 vendor makers (`#12` `#13` `#14`). → a notice that
   stays until acted on, plus an optional full-screen reminder.
2. **Google's own notices depend on an open tab, a browser permission, and not mirroring the screen.** `#1` `#2` `#3` `#5`. <!-- claim-ok -->
   → reminders from the always-running menu bar app.
3. **Focus / Do Not Disturb silences calendar notices.** `#7` `#8`. `[Hypothesis]` Notion Calendar's notice is a desktop notification
   that needs permission (a search summary of Notion's help says "allowing them in your device's settings"; not in the raw notes), so
   Focus can hold it back too. → our own window, not a system notification.
4. **Overlapping and back-to-back meetings: one alert, or alerts hiding each other.** `#4` `#35` `#36` `#37` `#38`. → one combined notice.
5. **Wrong or noisy reminders and clutter across calendars and accounts** (birthdays, holidays, focus blocks, personal blocks,
   duplicates). `#39` `#55` `#56` `#59` `#66` `#68` `#69`. → per-calendar tick, holidays and birthdays off by default, no reminders
   for all-day, declined, focus time, out of office; one row per meeting.
6. **Full-screen alerts on the wrong screen or during screen sharing.** `#17` `#18` `#47` `#83`. → the screen of the front window;
   capture exclusion tried (unverified); full screen falls back to the notice while the microphone is in use; Esc in one key.
7. **Trust: events that vanish or are stale.** `#20` `#46`. → the extra read before each reminder; close a notice when the meeting
   is cancelled.

## What this changes in the owner's brief (nothing in the goal)

- The owner's 2-minute default, 0/1/5/10/off choices, menu bar animation at minutes 1 and 0, and full-screen option all fit the
  evidence. Added from the research: one notice for overlapping meetings (pain 4), a 1-minute snooze on the full-screen reminder
  (`#77` `#78`), screen-share protection (pain 6), and "no reminder" rules for focus time and out of office (pain 5).
- Not added (kept small): per-calendar reminder levels like Meety's `#69`, several alerts per event `#45`, custom sounds `#81`
  (one optional system sound only).
