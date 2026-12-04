# Spec: Report a Problem… and setup errors that say what broke (0.3.1)

A tester on 0.3.0 saw, in the Welcome window after **Sign In to Google…**, only "Couldn't open the Calendar Desk window. Please
try again." The real reason went to the log file, and there was no way to send it. This spec covers the three systems.

## 1. Setup errors name the step

The setup of the Calendar window has these steps. Each has an id (used in the log and the tests), a plain error line (shown
in the Welcome window) and a short stage text (used in the report).

| id | what runs | error line in the window |
|---|---|---|
| `profile` | `firefoxpwa profile create` | Couldn't set up the Calendar Desk window's profile. |
| `site` | `firefoxpwa site install` | Couldn't install the Calendar Desk window. |
| `settings` | writing the profile's settings (user.js, icon) | Couldn't save the Calendar Desk window's settings. |
| `first-start` | the browser engine's first start with no window | The Calendar Desk window couldn't start for the first time. |
| `engine` | downloading the browser engine | Couldn't download the browser engine for the Calendar Desk window. Check your internet connection. |
| (unknown) | anything else | Couldn't open the Calendar Desk window. |

- The error row of the Welcome window keeps the new Welcome look (the translucent warning row under the white pill button,
  light and dark). The primary pill says **Try Again** while the error shows; next to or under the row is a second, quieter
  white pill or link **Report a Problem…**. Every error row of Welcome (sign-in and install) has **Report a Problem…**.
- The log line (`manly-calendar.log` on the Mac, the app's log file on Windows and Linux), filtered as in section 2:
  `setup failed: step=<id> command="<command line>" exit=<status> output: <last 10 lines of its output joined with " | ">`
  (`exit=none` when the step ran no command, for example a file it could not write; then `output:` carries the error text).
- Test hook: `NEXTCAL_FAKE_SETUP_FAIL=<id>` makes that step fail at its start, before it runs anything (no engine starts, no
  window opens), with a made-up command, exit status 1 and an output line that holds an email address and the home folder
  (so the log shows the filter at work). On the Mac the step's background preparation and Sign In's retry both fail.

## 2. The report

**Report a Problem…** is in the menu bar menu (Mac, next to Settings & More…), the tray menu (Windows, Linux), Settings
(Windows, Linux) and on every error row of Welcome. It opens a small window in the Welcome look (purple background, white
text): a title "Report a Problem", one line "Check the details below. Nothing is sent until you choose to.", the report in a
read-only, selectable, monospaced text area on the translucent veil, an optional one-line note field ("What happened?
(optional)") and an optional email field ("Your email, if you'd like an answer (optional)"), and white pill buttons
**Send Report** (the main one), **Open GitHub Issue…** and **Copy**. Copy puts the whole report on the clipboard and says
"Copied". Open GitHub Issue… copies the whole report, opens the issue page in the browser and says "Paste the details into
the issue". Nothing is sent until the person presses Send Report or sends the issue themselves.

The way to send is one small piece per system (`ReportSender`), chosen in one place in the code, so another way can
replace it later. Two for now:

- **Send Report** posts the report, already filtered and shown, as JSON to `ReportService.url`
  (`https://reports.manlybeachlabs.com/v1/report`, one constant; `NEXTCAL_REPORT_URL` overrides it, for tests). Timeout 15 s.
  Body, UTF-8 (the service's contract, matched exactly):

  ```json
  {"app": "Calendar Desk", "version": "0.3.1", "build": "301", "os": "macos" | "windows" | "linux",
   "os_version": "15.1.1 (24B91)", "arch": "arm64" | "x64", "translated": false | true | null, "free_gb": 12.3 | null,
   "stage": "<Setup stage line>", "step": "site" | null, "message": "<the note, or empty>", "email": "<typed; left out when empty>",
   "log": ["<filtered line>", "..."]}
  ```

  Limits: `version` is x.y.z; `build` at most 40 characters; `stage` and `step` at most 80 characters (cut with `…`);
  `message` at most 4000 characters; `log` at most 48 KB in total (UTF-8 bytes of the lines), the oldest lines dropped
  until it fits. Never a field named `website`. Content-Type `application/json`, User-Agent `CalendarDesk/<version> (<os>)`.
  Answers: 201 `{"id": …}` (new) and 200 `{"id": …}` (the same report again within the hour) → "Sent. Thank you. Report
  <id>". 400, 413, 429, 503 `{"error": "<plain message>"}` → that message, with Copy and Open GitHub Issue…. Anything else
  (offline, timeout, another status, no id) → "Couldn't send the report. Copy it or open a GitHub issue instead.", with Copy
  and Open GitHub Issue…. The note and the email are sent as the person typed them (they see them); the email field is
  checked only for an `@`.
- **Open GitHub Issue…** as below.

There is no email sender (no public address).

### The filter

Pure function `filter(text, home, userName, known[])`. Rules, in this order (the reference implementation,
`shared/tests/report_reference.py`, is the contract; `shared/tests/fixtures/report-log.txt` →
`shared/tests/expected/report-filter.txt` is the golden both the Mac and the core tests compare to):

1. each `known` string (meeting titles the app holds, the person's full name), case-insensitive → `<meeting>`
2. a Windows user folder `X:\Users\<name>` (either slash) → `~`
3. the home folder itself, written with `/` or `\` → `~`
4. `/Users/<name>` (not `/Users/Shared`) and `/home/<name>` → `~`
5. `data:<type>;base64,<data>` → `data:…`
6. web addresses `http(s)://` and `ws(s)://` keep their scheme and host; any path or query becomes `/…`
7. email addresses → `<email>`
8. `cookie`, `set-cookie`, `authorization`, `token`, `access_token`, `refresh_token`, `id_token`, `api_key`, `private_key`,
   `secret_key`, `client_secret`, `secret`, `password`, `passwd`, `sid`, `hsid`, `ssid`, `apisid`, `sapisid`, `nid`,
   `__Secure-…` followed by `:` or `=`: the value → `<hidden>` (a `Bearer x` value, a quoted value or up to `;`, `,`, `&` or space)
9. `Bearer <token>` → `Bearer <hidden>`
10. `title`, `summary`, `subject`, `event` followed by `:` or `=` and a quoted value → `<hidden>`
11. calendar lines starting `SUMMARY`, `DESCRIPTION`, `LOCATION`, `ATTENDEE`, `ORGANIZER` → `<NAME>:<hidden>`
12. any run of 32 or more letters, digits, `_` or `-` → `<hidden>`
13. the user name as a whole word (3 letters or more), case-insensitive → `<user>`

### The report text

Built from facts, then the last 60 log lines after the filter (golden: `shared/tests/expected/report-sample.txt`):

```
Calendar Desk problem report
(Private details are removed: email addresses, meeting titles and links, cookies, tokens, keys and your user name.)

App: Calendar Desk <version> (build <build>)
System: <system and version>
Chip: <chip> (<architecture>)
Runs translated: <no | yes (Rosetta) | yes (x64 on Arm)>
Free disk space: <n.n> GB          (bytes / 1 000 000 000, one decimal)
Setup stage: <the failed step's error line and its command and exit status, or the Welcome stage, or "finished">
Time: <yyyy-MM-dd HH:mm ±hh:mm>

Last log lines:
<lines>
```

### The GitHub issue address

`https://github.com/manlybeachlabs/calendar-desk/issues/new?title=…&body=…`, percent-encoded (UTF-8; only
`A–Z a–z 0–9 - . _ ~` stay as they are). Title: `Problem: <stage>` (or `Problem report` with no stage), at most 120
characters (cut with `…`). Body: "What happened?" with a prompt, the six short facts (each at most 120 characters) and
"The full report is on your clipboard: paste it below." The log lines are never in the address. An address longer than 1900
characters drops the facts.
