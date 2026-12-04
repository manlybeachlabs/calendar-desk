# Spec: a shortcut joins the meeting while its reminder shows

Status: 0.3.1. Builds on the reminders spec (`docs/spec-reminders-accounts.md`, REQ-REM-xx) and the "one alert per minute" rule (CASE-REM-60).

## What the person gets

While a meeting reminder is on screen (the corner notice, the full-screen card, or only the menu bar / tray signal), a system-wide
shortcut joins the meeting, even when another app is in front. The rest of the time the shortcut is not held: the keys go to the app
in front as if Calendar Desk were not running.

| | Mac | Windows | Linux |
|---|---|---|---|
| Default | ⌃⇧J (Control-Shift-J) | Win+Alt+J | Super+Alt+J |
| How it is held | Carbon `RegisterEventHotKey` (exclusive), no Accessibility permission | `RegisterHotKey` with `MOD_NOREPEAT` on a message window | X11: `XGrabKey` on the root window. Wayland: the GlobalShortcuts portal where the desktop has it, else the desktop's own keyboard settings run `calendar-desk --join-meeting` |
| Held | only while a reminder shows | the same | the same (X11); portal: the session is opened when a reminder shows and closed after it |

Why this default: see "Conflict check" below.

## Rules (shared; C# in `core/CalendarDesk.Core/JoinShortcut.cs`, the Mac mirror in `apps/macos/Sources/CalendarDesk/JoinShortcut.swift`)

- **REQ-KEY-01 Hold only while a reminder shows.** `ShouldHold(settings, output)` is true when the shortcut is not Off and the planner's
  output has a full-screen card, or a notice row, or a menu bar / tray signal. Otherwise false. The app registers when it turns true and
  releases at once when it turns false (Join, Dismiss, Snooze, the 10-minute close, a click on the menu bar that stops the signal while
  nothing else shows).
- **REQ-KEY-02 What it joins.** `Target(output)`: the card's first row if a card shows; else the notice's first row; else the first meeting
  of the signal. Join when the meeting has a call link, else Open Event (as the buttons do).
- **REQ-KEY-03 It clears the whole alert.** The engine call `JoinedByShortcut(key, cardKeys, t)` marks acted every meeting of the
  alert: `AlertKeys(cardKeys)` when a card shows, else `AlertKeys([key])` (the meeting and every other meeting that starts in the same
  minute). Notice, card and signal end on every surface, also in another running copy (the shared state file).
- **REQ-KEY-04 Never steal.** Registration is exclusive. If another app holds the combination (Mac: `eventHotKeyExistsErr`, or it is an
  enabled macOS system shortcut from `CopySymbolicHotKeys`; Windows: `ERROR_HOTKEY_ALREADY_REGISTERED`; X11: `BadAccess` on the grab),
  Calendar Desk does not take it. The lease is marked Taken: no retry until the reminder ends and a new one shows, or the shortcut
  changes. While Taken and a reminder shows, the notice and the card show one quiet line: "⌃⇧J is used by another app · Change…"
  (Change… opens Settings at Reminders; on the card it is the same way out as the Settings button: the card gives way to the notice).
  The log says `join shortcut: taken by another app (not stolen)`.
- **REQ-KEY-05 Settings.** In Reminders: a "Join shortcut" row with the current combination, a button to record a new one
  ("Press keys…", Esc cancels) and an Off switch (or "Turn off" item). Saved at once in `reminders.json` as
  `"joinShortcut": "alt+meta+j"` or `"off"`; a missing or damaged value means the default. One file, same key on all three systems.
- **REQ-KEY-06 A recorded combination is checked** by `Validate(shortcut, os)`: a letter A–Z or digit 0–9, at least two modifiers
  (Shift counts, but Shift plus one other is the minimum); a combination in the known-conflicts table of that OS is refused with
  "Used by <who>"; the old one stays.
- **REQ-KEY-07 The shortcut is shown** on the card's first Join button (the key cap shows the shortcut when it is held, else ↩ as
  before; Return still works on the card) and in the notice (a small key cap next to the first row's Join). Hidden when Off.
- **REQ-KEY-08 Linux on Wayland without the portal** says plainly in Settings: "Wayland lets only the desktop hold global keys. Add a
  shortcut in your desktop's keyboard settings that runs: calendar-desk --join-meeting". `--join-meeting` asks the running app (its
  `join-meeting` action over D-Bus) and does nothing when no reminder shows.

Labels: Mac `⌃⌥⇧⌘` + key (in that order); Windows `Win+Ctrl+Alt+Shift+J`; Linux `Super+Ctrl+Alt+Shift+J` (the logo key first, as Windows and GNOME write it). Stored form: lower case,
`ctrl+alt+shift+meta+j` in that order (`meta` = ⌘, Win, Super).

## The lease (pure, tested)

`ShortcutLease.Step(want, shortcut)` returns what to do: `None`, `Register(shortcut)`, `Release`, or `Release` then `Register` (the
shortcut changed while held). `Result(ok)` after a register: ok → Held; not ok → Taken(shortcut). Taken stays until `want` goes false
(then Free) or the shortcut changes. `Taken` is what the quiet line reads.

## Test language (the plan runners: `--reminder-plan` on the Mac and `PlanRunner` in core; the same golden file)

- `settings shortcut=alt+meta+j|off` sets the shortcut (and turns on the shortcut line below for the rest of the run).
- `shortcut-taken` makes the next registration fail (another app holds it).
- `shortcut[@HH:MM:SS]` presses the shortcut. Not held: prints `    shortcut pressed: not held, the keys go to the app in front`.
  Held: joins the target (REQ-KEY-02/03), the opened link is printed as the other joins print it.
- When the shortcut line is on, every look prints after the `bar:` line: `    shortcut: held alt+meta+j` | `free` | `off` |
  `taken by another app (not stolen): alt+meta+j`.

Every golden case sets `settings shortcut=alt+meta+j` (case 6: `off`) first, so the Mac and the C# runners print the same text.

Golden: `shared/tests/expected/rem-61-join-shortcut.txt`, cases:
1. one meeting (SOLO): 09:57 free; 09:58 notice → held; shortcut at 09:58:30 joins; next look free, nothing shown.
2. no reminder: 09:00 shortcut pressed → not held.
3. two at 10:00 (ALL), card: shortcut joins the first row and ends both meetings everywhere; Coffee at 10:30 still reminds.
4. two at 10:00 in the early notice (cover=off): shortcut joins the first, both 10:00 meetings end (same minute), signal ends.
5. signal only (lead=off, cover=off): 09:59 glow → held; shortcut joins; free.
6. off: `settings shortcut=off`; notice shows; shortcut pressed → not held.
7. taken: `shortcut-taken`; 09:58 notice → taken line; shortcut pressed → not held; reminder ends, a new reminder → held again.
8. five at 14:00 (many): card shows A, B, C +2; shortcut joins A, all five end.

## Conflict check (research, 4 Dec 2026)

See the table below; it decides the default and feeds the known-conflicts list of REQ-KEY-06.

Checked 4 Dec 2026 against the official shortcut pages (sources below). "free" = not on the page; "?" = could not be verified.

**Mac**

| Candidate | macOS + VoiceOver | Teams | Zoom | Slack | Chrome | Firefox | Safari, Edge | VS Code | JetBrains |
|---|---|---|---|---|---|---|---|---|---|
| ⌃⌥J | **VoiceOver: jump to linked item** | free | free | free | free | free | ? | ? | ? |
| ⌃⌥M | **VoiceOver: menu bar** | free | free | free | free | free | ? | ? | ? |
| ⌃⌥K | **VoiceOver: keyboard help** | free | free | free | free | free | ? | ? | ? |
| ⌃⌥⌘J | free | free | free | free | free | free | ? | ? | ? |
| **⌃⇧J (chosen)** | free | free | free | free | free | free | ? | ? | ? |

Also taken on the Mac: ⌥⌘J, ⌥⌘K, ⌥⌘M (browser consoles, Teams), ⇧⌘J (Chrome downloads), ⌃⌘K (Teams join), ⌃⌘M (Zoom mute all).

**Windows**

| Candidate | Windows, Game Bar | Word | Outlook | Teams | Zoom | Slack | Chrome, Firefox | JetBrains | AltGr |
|---|---|---|---|---|---|---|---|---|---|
| Ctrl+Alt+J | free | free | **Mark as not junk** | free | free | free | free | free | **Hungarian í** |
| Ctrl+Alt+M | free | **Insert comment** | **Mark for download** | **@mentions filter** | free | free | free | **Extract Method** | Hungarian <, Czech ^ |
| Ctrl+Alt+K | free | **AutoFormat** | **Search folder** | **Mark all read** | free | free | free | free | Czech, Slovak, Hungarian ł |
| Ctrl+Alt+Shift+J | free | free | free | free | free | free | free | **Select All Occurrences** | n/a |
| **Win+Alt+J (chosen)** | free (Game Bar uses R, G, B, M, PrtScn) | free | free | free | free | free | free | free | n/a |

**Linux**

| Candidate | GNOME (upstream schemas) | KDE Plasma (listed defaults) | Browsers, Slack |
|---|---|---|---|
| Ctrl+Alt+J | free | free (no full default dump read) | free |
| **Super+Alt+J (chosen)** | free (Super+Alt and Ctrl+Alt are used only with arrows, Esc and Tab) | free (same caveat) | free |

Google Meet's shortcuts are in-page only (its page could not be read); Zoom's global shortcuts are its own and the person can change them.
Excel, PowerPoint, Safari, Edge, Ubuntu's patched GNOME defaults and VS Code on the Mac could not be verified; a combination the person records
is still checked against the list in `JoinShortcut` and, at registration, against whatever the system says is held (REQ-KEY-04).

**Why these defaults.** Two modifiers and a letter, and the letter is J for Join. On the Mac, Control-Option is VoiceOver's own modifier, so ⌃⌥J
would collide for VoiceOver users; ⌃⇧J is free everywhere we looked. On Windows, Ctrl+Alt is the same key as AltGr on many European
keyboards: a system-wide Ctrl+Alt+J would swallow a typed letter (Hungarian í) while a reminder shows, and Outlook uses it; Win+Alt+J is
free, and AltGr can never make it. Linux gets the same keys as Windows (Super is the Windows key), free in GNOME and KDE.

Sources: support.apple.com/en-us/102650; Apple VoiceOver command guides; Microsoft keyboard shortcut pages for Windows, Game Bar, Word,
Outlook and Teams; Zoom KB0067050; Slack 201374536; Chrome 157179; Firefox DevTools shortcuts; JetBrains default keymaps; VS Code default
keybindings; KDE Plasma shortcuts documentation; GNOME gsettings-desktop-schemas, gnome-settings-daemon, gnome-shell and mutter schemas;
xkeyboard-config symbols (hu, cz, sk, pl, de, fr, se, no) for AltGr.
