# Spec: the problem report form, Send to the report service, Send Feedback… (0.3.1, step 2)

Step 1 ([spec-report-problem.md](spec-report-problem.md)) gave every setup step a plain error line, a log line with the real
reason, and a read-only report window. This step replaces that window with a short form, follows the report service's
contract (version 1.1) and its scrub rules (version 2), and adds the after-crash prompt and **Send Feedback…**. The setup
step table and the `setup failed:` log line of step 1 stay as they are.

Service: `https://reports.manlybeachlabs.com`, `GET /v1/challenge`, `POST /v1/report`. App id `calendar-desk`.
`NEXTCAL_REPORT_URL` (tests) overrides the report address; the challenge address is the same with `/v1/report` replaced by
`/v1/challenge`. Contract copy: [shared/tests/report-contract/](../shared/tests/report-contract) (the JSON schema, the scrub
rules and their cases, copied from the service).

## 1. The scrubber (replaces the step 1 filter everywhere)

One pure function per system, `scrub(text, literals) -> (text, removed)`, used for every log line written to disk (as in
step 1) and for every file of a report.

0. **Clean the text**: `\r\n` and a lone `\r` become `\n`; remove every character the service refuses in long text:
   U+0000–U+0008, U+000B, U+000C, U+000E–U+001F, U+007F, U+00AD, U+061C, U+200B–U+200F, U+2028–U+202E, U+2060–U+2069, U+FEFF.
1. **The rules of `rules.json` (version `"2"`)**, in order, each over the whole text, replacing every match, flags `i` (ignore
   case) and `m` (`^`/`$` at line ends), `$1` = first group; count each match under the rule's category.
2. **Literals** (they cannot be found by pattern), **after the rules** (run before them, the account name would break an
   email address such as `jane@example.com` before the email rule sees it), case-insensitive, each skipped when shorter than
   3 characters or when it occurs inside the text of a replacement (`email`, `name`, `user`, `host`, `title`, `token`, `ip`,
   `mac`, `removed`, `temp`, `disk`, `meeting link`, `private key`, `local`: so `link`, `ink` and `key` are skipped, a longer
   literal such as `meeting links` is not), in this order:
   - each meeting title the app holds → `[title]` (counted as `titles`);
   - the person's full name → `[name]` (`names`);
   - the computer name, in each of these forms (longest first, duplicates once): as the system gives it; with spaces
     turned into `-`; with `'` and `’` removed and spaces turned into `-` → `[host]` (`names`);
   - the account name, as a whole word (not inside a longer run of letters, digits or `_`) → `[user]` (`names`).
3. `removed` (the scrub's own counts) = the six counts `emails, names, paths, links, tokens, titles`.

**Counts in a report.** Log lines are already scrubbed when they are written to disk, so scrubbing them again when the form
opens finds nothing. The counts shown in a file's row and sent as its `removed` are therefore the placeholders in the file's
final text (after the scrub, the limits and the body fit), counted with these patterns (flag `m`):

| kind | pattern |
|---|---|
| emails | `\[email\]` |
| names | `\[(?:host|user|name|ip|mac)\]` and a home folder `(?:^|(?<=[\s"'=(:/]))~(?=[/\\\s"']|$)` |
| paths | `\[(?:temp|disk)\]` |
| links | `\[meeting link\]` and `\?\[removed\]` |
| tokens | `\[token\]` and `\[private key\]` |
| titles | `\[title\]` |

For every scrub case these counts of `expected.txt` equal `removed.json` (a test checks it).

Each system holds the rules as a table in code; a test checks that table against `shared/tests/report-contract/rules.json`.
.NET: `RegexOptions.CultureInvariant`. Passing means: for every folder in `shared/tests/report-contract/scrub-cases/`,
`input.txt` (no literals) becomes exactly `expected.txt` with exactly `removed.json`, and scrubbing `expected.txt` again
removes nothing. The Python reference (`shared/tests/report_reference.py`) is the contract for everything else here.

Where the app logs a meeting title, it writes it as `[[title:…]]`.

## 2. What the app collects (only when the form opens, never sent before Send)

**Facts** (top-level fields of the report):

| field | Mac | Windows | Linux |
|---|---|---|---|
| `version`, `build` | CFBundleShortVersionString, CFBundleVersion | assembly version (x.y.z), file version build | the app's version, build |
| `os`, `os_version` | `macos`, `15.1.1 (24B91)` | `windows`, `10.0.26100` | `linux`, PRETTY_NAME of os-release |
| `arch` | `arm64` / `x86_64` (machine) | `arm64` / `x64` | `arm64` / `x64` |
| `translated` | `sysctl.proc_translated` | x64 process on an Arm machine | `null` |
| `free_gb` | free space of the home volume, GB (bytes / 10⁹), one decimal | same | same |

`build` and `os_version` are made to fit the schema (characters outside the allowed set become a space, runs of spaces
become one, trimmed, cut to the limit; an empty result becomes `unknown`); for `arch` such characters are dropped.

**stage / step** (plain words, `[A-Za-z0-9 _.,'()/-]`, at most 80): `stage` is `setup` when the form comes from a setup
error, `welcome` when setup has not finished, otherwise `running`; `step` is the failed step's plain name — `create profile`,
`install web app`, `save settings`, `first start`, `download engine`, `unknown step` — or `none`. Feedback leaves both out.

**Issues** ("What we noticed"): only those found, each shown with Yes / No / Not sure, starting on **Yes**
(`confirmed`: `true`, `false`, `null`):

| code | title | when |
|---|---|---|
| `setup.<id>_failed` (`profile`, `site`, `settings`, `first-start`, `engine`, `unknown`) | the step's error line (step 1 table) | a setup step failed in this run (detail: `command: <command>, exit status <n>`, scrubbed) |
| `app.quit_unexpectedly` | Calendar Desk quit unexpectedly last time. | the crash marker was found at start (section 5) |
| `system.translated` | Calendar Desk runs translated (Rosetta). — Windows: (x64 emulation on Arm). | `translated` is true |
| `disk.low` | Only <n.n> GB of disk space is free. | `free_gb` below 5 |
| `engine.missing` | The browser engine is not installed. | firefoxpwa or its Firefox runtime is not found |

Feedback has no issues (`[]`).

**Files** (`files[]`, in this order; each scrubbed once when the form opens; the text shown by View is the text sent):

| name | kind | holds |
|---|---|---|
| `about.txt` | `diagnostic` | the facts in words (below) |
| `setup.log` | `setup` | the setup log of the last setup run (section 3) |
| `app.log` | `app-log` | the last 200 lines of the app's log file |

`about.txt`:

```
App: Calendar Desk <version> (build <build>)
System: <system and version>
Chip: <chip> (<arch>)
Runs translated: <no | yes (Rosetta) | yes (x64 emulation on Arm) | unknown>
Free disk space: <n.n GB | unknown>
Setup stage: <the failed step's error line, or "welcome", or "finished">
Web app tool: <firefoxpwa version | not installed>
Browser engine: <Firefox runtime version | not installed>
```

A missing file (no setup run yet, no log) is left out. For **feedback**, `about.txt` starts ticked and the logs start unticked.

**Limits** (contract): at most 12 files; each file at most 262 144 bytes of UTF-8; the whole JSON body at most 1 000 000 bytes
(under the service's 1 MB). A file over its limit loses its **oldest lines first** (a single line over the limit is cut to the
limit at a character boundary); when the body is still too big, the largest log file loses more of its oldest lines. The
file's row then says `<n> oldest lines left out to fit`. The form fits the body when it opens, with the note and the email still empty and 30 000 bytes kept free for them (so what
the person types later never makes the body too big, and the rows and View already show what is sent); the email is at most 254 characters.

## 3. More detailed setup log

Each setup run starts a new `setup.log` next to the app's log file (the old one is replaced), and every line written there
is scrubbed. One line per command, before and after:

```
<yyyy-MM-dd HH:mm:ss> setup start (version <v>)
<time> run step=<id> command="<command line>"
<time> done step=<id> exit=<status> output: <last 5 lines of output joined with " | ">
<time> setup failed: step=<id> command="…" exit=<status> output: … (the step 1 line, also in the app log)
<time> setup finished
```

## 4. The form

One window per system (Welcome look of step 1), replacing the read-only text. Title **Report a Problem** (feedback:
**Send Feedback**). Top to bottom:

1. The notice, always visible: **Nothing is sent until you press Send. Private details are removed from every file below.**
2. **What we noticed** — one row per issue: its title and a Yes / No / Not sure choice. None found: "Nothing unusual found."
   (Hidden for feedback.)
3. **What happened?** — multi-line, optional (feedback: **Your message**, required: Send stays off until it has text).
4. **Your email (optional)** — one line under it: "Only used to answer this report."
5. **Files we'll send** — one row per file: a tick box (unticked = left out of the report), the name, the size
   (`812 bytes`, `12 KB`, `1.2 MB`: 1 KB = 1024 bytes; under 1024 bytes in bytes, then whole KB, from 1 MB on with one decimal), and the removed line, and
   **View**. Removed line: `removed: 2 emails, 1 name, 3 paths` (order emails, names, paths, links, tokens, titles; singular
   for 1; zero kinds left out), `nothing to remove` when all are zero; then `; <n> oldest lines left out to fit` when trimmed.
   View opens the file's text, read-only and selectable, monospaced, in a small window of its own.
6. A status line (empty at first).
7. Buttons, one row: **Copy** and **Open GitHub Issue…** quiet on the left, **Send Report** (feedback: **Send**) primary on
   the right. Esc closes the window (also while sending: the send carries on and its answer is dropped).

**Copy** puts the report text on the clipboard (below) and says "Copied". **Open GitHub Issue…** copies the same text and
opens the issue page of step 1. The email is never in the copied text nor in a GitHub address.

Report text (golden in the reference):

```
Calendar Desk problem report
<about.txt lines>

What we noticed:
- <title> — <Yes|No|Not sure>          ("- Nothing unusual found." when none)

What happened:
<note, or "(no note)">

=== <file name> (removed: …) ===
<file text>
```

(one `===` block per ticked file; feedback starts "Calendar Desk feedback" and has no "What we noticed").

**Send**: the button turns off and the status says "Sending…". Get a challenge (timeout 15 s), check it (`^v1\.\d{1,2}\.\d{13}\.[0-9a-f]{32}\.[0-9a-f]{64}$`;
difficulty = the larger of the answer's `difficulty` and the number after `v1.`, at most 32), solve it **off the main
thread**, then POST the report (`Content-Type: application/json`, User-Agent `CalendarDesk/<version> (<os>)`, timeout 30 s).
A new challenge for every send and every Try Again.

- `201` / `200` with an `id` → status "Sent. Report number <id>" and a small **Copy** next to it (copies the id). Send stays
  off; the form stays open until closed.
- `400`, `413`, `429`, `503` with `{"error": …}` → "Couldn't send the report: <error>" and **Try Again**; for `429` and `503`
  add " You can open a GitHub issue instead."
- Anything else (offline, timeout, another status, no id, a bad challenge) → "Couldn't send the report. Check your internet
  connection and try again." and **Try Again**.
- The form keeps everything typed and ticked after a failure.

Before sending, the app refuses (status line, nothing sent) a note with more than 3 links (matches of `\b(?:(?:https?|ftp)://|www\.)[^\s]+`, so `https://www.x` is one) ("Please keep to 3 links or fewer
in your note.") and an email that does not look like `x@y.z` ("That email address doesn't look right.").

**Proof of work**: for `n = 0, 1, 2, …`: SHA-256 of the UTF-8 bytes of `challenge + decimal(n)`; stop at the first hash with
at least `difficulty` leading zero bits. Test vector: challenge `v1.16.1764838800000.` + 32 `0` + `.` + 64 `0` → `121421`.

**Payload** (keys in this order; `email` only when typed; never `website`):

```json
{"app": "calendar-desk", "version": "…", "build": "…", "os": "macos", "os_version": "…", "arch": "…", "translated": false,
 "free_gb": 12.3, "trigger": "error" | "menu" | "after-crash" | "feedback", "stage": "…", "step": "…",
 "issues": [{"code": "…", "title": "…", "detail": "…", "confirmed": true}], "user": {"message": "…", "email": "…"},
 "files": [{"name": "…", "kind": "…", "text": "…", "removed": {"emails": 0, "names": 0, "paths": 0, "links": 0, "tokens": 0, "titles": 0}}],
 "scrubber_version": "2", "pow": {"challenge": "…", "nonce": "…"}}
```

`user.message` is the note trimmed of spaces at both ends, cleaned as in 1.0 (not scrubbed: the person wrote and sees it).

## 5. After a crash

At every GUI start the app looks for the marker file `running` in its settings folder (Mac `NEXTCAL_HOME`, Windows and Linux
the app's data folder), then writes it (pid and time). A clean quit removes it. If the marker was there at start, then a small window asks once:

> **Calendar Desk quit unexpectedly last time. Send a report?**  [Not Now] [Review Report…]

(It shows about a second after start, also on top of Welcome: a crash during setup is the case that matters most.)

Review Report… opens the form with trigger `after-crash` (issue `app.quit_unexpectedly`). Not Now closes it; that crash is
never asked about again (the marker of the new run is a new run). Test modes (`--…` command-line checks) never read or write
the marker.

## 6. Send Feedback…

In the menu right under **Report a Problem…** (Mac menu bar menu, Windows tray, Linux tray and Settings). A small chooser:

- **Open a GitHub issue (recommended)** — opens
  `https://github.com/manlybeachlabs/calendar-desk/issues/new?labels=feedback&title=Feedback%3A%20&body=<encoded body>`, body:
  `**Your feedback**\n\n\n**Details**\nApp: Calendar Desk <version> (build <build>)\nSystem: <system and version>\n`
  (percent-encoded as in step 1).
- **Send a message** — the form in feedback mode (section 4), trigger `feedback`.
- **Cancel**.

## 7. Tests (all systems unless said)

- Scrub: the rules table equals `rules.json`; every scrub case byte for byte with its counts, and scrubbing again removes
  nothing; the literals (golden in the reference).
- Proof of work: the test vector; a difficulty-8 challenge solved and checked.
- Payload: built from `shared/tests/fixtures/report-form-*.json` (facts, logs, literals, answers) and compared with the
  reference's `shared/tests/expected/report-form-*.json` as parsed JSON; the Python reference test validates every expected
  payload against the v1.1 schema (jsonschema). Scenarios: setup error, menu, after-crash, feedback, limits (a 40 000-line log).
- Rows and text: the removed lines, sizes, report text, GitHub addresses (feedback and problem) against the reference goldens.
- Send against a fake server: 201 → id; 400 → its error; 429 → error plus the GitHub line; network failure → the plain line;
  the server checks the proof of work and that the body follows the schema.
- Crash marker: missing → no prompt; present → prompt once, and a new marker written; clean quit removes it.
