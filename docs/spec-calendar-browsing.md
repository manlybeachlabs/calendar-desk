# Calendar browsing: specification

**Status:** Confirmed for the free app · **Test cases:** [test-cases-calendar-browsing.md](test-cases-calendar-browsing.md) · **How the app is built:** [how-it-works.md](how-it-works.md)

"Browsing" is everything a person does with a meeting after they see it in the menu bar: open it, join it, open its documents, open Google Calendar itself, and what the Calendar window does when they do. It also covers how the menu itself is read: sections, upcoming meetings only, long lists.

This page describes what Calendar Desk should do. Where the app did something else, the app was changed to match (listed in [CHANGELOG.md](../CHANGELOG.md)).

## Words used here

- **Calendar app**: the "Google Calendar" web app that Calendar Desk sets up (a Firefox PWA). It has its own window, its own Dock icon and tabs, and it is already signed in to Google.
- **Default browser**: whatever the Mac opens for a web link (Safari, Chrome, ...).
- **Row**: one meeting line in the menu. **Join**: the small button at the right end of a row.
- **Verification tags:** `[auto]` verified by an automated test on any Mac (`apps/macos/Tests/run.sh`); `[vm]` needs the real Calendar app, run in a macOS test machine; `[none]` cannot be checked here (needs a real Google account or a person looking).

## Outcome and scope

Every click from the menu lands in the right place in one step: the event in the Calendar app, the call in the right app, the document where the person is already signed in. A click never opens a second Calendar window, never reloads the page the person is on, never stops an app that still has a window, and never opens an unsafe link.

Not in scope: editing events, creating events, notifications and sounds, other days than today and tomorrow in the menu.

## Requirements

| ID | Requirement | Status | Verified |
|---|---|---|---|
| REQ-BROWSE-01 | Clicking a meeting row opens the Calendar app on the week view of the event's day with that event selected. It never opens the default browser. | Confirmed | `[auto]` address and routing, `[vm]` the real window |
| REQ-BROWSE-02 | The address is `https://calendar.google.com/calendar/u/0/r/week/<year>/<month>/<day>` plus `?eid=<id>` when the event has an id. The id is percent-encoded exactly once. Without an id (private calendar address) only the day is opened. | Confirmed | `[auto]` |
| REQ-BROWSE-03 | The day is the event's start day in the viewer's time zone. An all-day event keeps its own date in every zone. An event that crosses midnight uses the day it starts. Each instance of a recurring event has its own id and opens that instance. | Confirmed | `[auto]` |
| REQ-BROWSE-04 | A row shows a Join button only when the event has a call link from a known call service (Google Meet, Zoom, Microsoft Teams, Webex, Whereby, GoTo). Look-alike addresses (`zoom.us.example.com`, `evilzoom.us`) are not call links. The first call link found wins. | Confirmed | `[auto]` |
| REQ-BROWSE-05 | Join and the row are two separate click targets. A click on Join starts the call and does not open the event; a click on the row does not start the call. Each has its own hover state. Join is a quiet neutral pill with a video icon, a little darker on hover, never a loud colour. | Confirmed | `[auto]` the handlers, `[none]` the hover look |
| REQ-BROWSE-06 | Join goes by the same rule as every link: Google Meet opens in the Calendar app (same sign-in); Zoom, Teams, Webex, Whereby and the others open in the default browser, which hands the call to the installed app. | Confirmed | `[auto]` routing, `[vm]` Meet in the real window |
| REQ-BROWSE-07 | Under a row, up to 3 documents and links of the event are listed, attachments first, then links from the description and location. Call links, calendar pages and sign-in pages are left out; the same address is listed once. More than 3: a quiet "+N more" line that opens the event. | Confirmed | `[auto]` |
| REQ-BROWSE-08 | A link of an event opens by its host. Google hosts (`google.com` and its sub-domains, `g.co`, `googleusercontent.com`) open in the Calendar app, as a new tab. Every other host opens in the default browser. | Confirmed | `[auto]` routing, `[vm]` the tab |
| REQ-BROWSE-09 | Only `http` and `https` addresses that have a host and are at most 4096 characters long are ever opened. `javascript:`, `file:`, `data:`, `mailto:`, custom schemes, addresses without a host, and empty or very long text are dropped: nothing opens and nothing is shown to the person. | Confirmed | `[auto]` |
| REQ-BROWSE-10 | Without the Calendar app (not set up, or its connector `firefoxpwa` missing) every click that would open it opens the default browser instead: the page itself, or `calendar.google.com` for "Open Calendar Desk". A click is never lost. | Confirmed | `[auto]` the decision, `[vm]` the real fallback |
| REQ-BROWSE-11 | "Open Calendar Desk" (menu item and ⌘O) brings the existing Calendar window to the front. It never makes a second window. If the app is not running it starts it. | Confirmed | `[auto]` the decision, `[vm]` the window |
| REQ-BROWSE-12 | A link opens as a new tab of the existing Calendar window. The tab the person was on is not reloaded and keeps its place. | Confirmed | `[auto]` the settings and command, `[vm]` the tabs |
| REQ-BROWSE-13 | Calendar Desk never stops a Calendar app process that may still have a window (on screen, minimised, on another desktop, or closed with the process alive). It stops and restarts it only when it has no window-sized window at all, and then no window is lost. See the table in FLOW-05. | Confirmed | `[auto]` the decision, `[vm]` the real states |
| REQ-BROWSE-14 | The menu lists upcoming and running meetings only: a meeting disappears from the minute it ends. Sections are "Today · <date>" and "Tomorrow · <date>"; all-day events come first, then by start time. A meeting that began before midnight and is still running stays under Today with the running mark `▸`. | Confirmed | `[auto]` |
| REQ-BROWSE-15 | With no timed meeting left in a section the menu says "No more meetings today" (Today) or "No meetings" (Tomorrow). The menu bar then shows no text, only the idle icon (umbrella 05:00 to 19:00, moon otherwise) with the tooltip "No more meetings today". An empty calendar looks the same. | Confirmed | `[auto]` |
| REQ-BROWSE-16 | All-day events are listed under every day they cover, with the words "All day". They do not count as meetings: with only all-day events left the "No more meetings today" line still shows. | Confirmed | `[auto]` |
| REQ-BROWSE-17 | The menu has no cap on the number of meetings (macOS scrolls a long menu). Links are capped at 3 per meeting (REQ-BROWSE-07). Every row of a long menu opens the right event. | Confirmed | `[auto]` |
| REQ-BROWSE-18 | Long titles are cut with "…": 44 characters in the menu, 16 in the menu bar. Titles with accents, other scripts and emoji are shown and opened like any other. | Confirmed | `[auto]` |
| REQ-BROWSE-19 | The menu has a "Join “<title>”" item (⌘J) for the running meeting, or else the next one, when it has a call link. | Confirmed | `[auto]` |
| REQ-BROWSE-20 | A click on a row, Join or a link closes the menu first. A row can also be chosen with the arrow keys and Return (it opens the event). | Confirmed | `[none]` (needs a person at the keyboard) |
| REQ-BROWSE-21 | When the menu has no data it says why in one plain line, with Refresh Now and Open Calendar Desk still available: "Loading…", a plain error line (never a path or a raw error), or the live-updates pause line. | Confirmed | `[auto]` |
| REQ-BROWSE-22 | Starting the Calendar app is single-flight. After Calendar Desk has started (or restarted) it, for 5 seconds or until its window is on screen, a request without a page is dropped (the window is coming) and a request with a page waits. Of the pages that wait only the latest is opened, once, when the app is up (decision: the latest wins, earlier ones are dropped). The state is a small file with a lock, so requests from different processes count. | Confirmed | `[auto]` the decisions and ten processes at once, `[vm]` tabs after a cold start |
| REQ-BROWSE-23 | The same address asked again within 2 seconds opens one tab, not one per click (also in the default browser). Different addresses each open. | Confirmed | `[auto]`, `[vm]` |
| REQ-BROWSE-24 | After the Calendar app is started from nothing, its window is brought to the front once it is on screen, as when it was already running. | Confirmed | `[auto]` the plan, `[vm]` the real window |
| REQ-BROWSE-25 | Known behaviour, not ours: in the Calendar app ⌘Q first shows Firefox's own question ("Quit Firefox or close current tab?" or "Close window and quit Firefox?"). Answer it to quit. Calendar Desk cannot change it. | Confirmed | `[vm]` seen; documented in troubleshooting |
| REQ-BROWSE-26 | Install flow: the Terminal script tells the person what to do if Apple's Command Line Tools dialog is hidden behind it, and asks that dialog to come forward. When the script ended and a tool is still missing, the Welcome window says "That did not finish. Press Install in Terminal to try again." (within the word budget, no sizes, no chevron). | Confirmed | `[auto]` the text and the choice, `[vm]` the dialog in front |

## FLOW-01: open a meeting in the Calendar app

```gherkin
Feature: Open a meeting from the menu
  Scenario: FLOW-01-M1 A person clicks a meeting row
    Given the menu is open and the Calendar app is set up
    When the person clicks the row "09:45–10:15  1:1 with Sam"
    Then the menu closes
    And the Calendar app shows the week of 1 December, with that event selected
    And the default browser did not open

  Scenario: FLOW-01-M2 Every instance of a recurring meeting opens itself
    Given a weekly meeting with an instance today and one next week, each with its own event id
    When the person clicks today's row
    Then the address carries today's id and today's date, not the id of any other instance

  Scenario: FLOW-01-O1 An all-day event
    Given an all-day event on 2 December
    When the person clicks its row, in any time zone
    Then the week view is on 2 December

  Scenario: FLOW-01-O2 A meeting that crosses midnight
    Given a meeting from 23:00 to 00:30
    When the person clicks its row before midnight
    Then the week view is on the day the meeting starts
    And after midnight the meeting is still listed under Today with the running mark, and a click opens the same page

  Scenario: FLOW-01-O3 Time zones
    Given the same event starts at 14:30 on 2 December in Ho Chi Minh City
    When the Mac is set to Los Angeles time and the person clicks the row
    Then the week view is on 1 December (the viewer's day), with the same event id

  Scenario: FLOW-01-O4 An id with spaces, symbols, accents or other scripts
    Given an event id that contains "+", "/", "=", a space, "é" or Vietnamese letters
    When the person clicks the row
    Then the address carries the id percent-encoded once and the event opens

  Scenario: FLOW-01-O5 No event id (private calendar address)
    Given the events come from a private calendar address, which has no Google ids
    When the person clicks a row
    Then the week view of that day opens with no event selected

  Scenario: FLOW-01-O6 The same row clicked again and again
    When the person clicks the same row several times within 2 seconds
    Then one tab opens; a different row still opens its own tab

  Scenario: FLOW-01-E1 The Calendar app is not set up
    Given the Calendar app does not exist yet
    When the person clicks a row
    Then the default browser opens the week view address (the person may have to sign in there)
    And nothing else happens

  Scenario: FLOW-01-E2 The click handler is reached from the keyboard
    Given the menu is open
    When the person moves to a row with the arrow keys and presses Return
    Then the same page opens as for a mouse click
```

Verification: M1, M2, O1 to O5 and E1 `[auto]` for the address and the route (`week-view-*`, `click-all-*`, `open-table`); M1, E2 also `[vm]` or `[none]` for what the real window shows.

## FLOW-02: join a call

```gherkin
Feature: Join from the menu
  Scenario: FLOW-02-M1 Join a Google Meet call
    Given a meeting with a Google Meet link and the Calendar app set up
    When the person clicks Join on its row
    Then the menu closes
    And the Meet page opens in the Calendar app, as a new tab
    And the event itself did not open

  Scenario: FLOW-02-M2 Join a Zoom, Teams, Webex, Whereby or GoTo call
    Given a meeting whose link is on one of those services
    When the person clicks Join
    Then the link opens in the default browser, which hands the call to the installed app
    And the Calendar app is not involved

  Scenario: FLOW-02-M3 Join from the menu item
    Given the running meeting (or else the next one) has a call link
    When the person chooses "Join “<title>”" or presses ⌘J
    Then the call opens exactly as with the Join button on its row

  Scenario: FLOW-02-O1 No Join button without a call link
    Given a meeting with only a place ("Room 4") or only a link to some other web page
    Then its row has no Join button and the menu has no Join item for it
    And a link on an address that only looks like a call service (zoom.us.example.com) is not a call link

  Scenario: FLOW-02-O2 Several links in one description
    Given a description with a web page link first and a Teams link after it
    Then the Teams link is the call link, and the web page is listed as a document

  Scenario: FLOW-02-O3 Join in the Calendar app, which is not set up
    Given Meet is the call link and the Calendar app does not exist
    When the person clicks Join
    Then the default browser opens the Meet link

  Scenario: FLOW-02-E1 The call link is unsafe
    Given a call link that is not an http or https address
    When the person clicks Join
    Then nothing opens
```

Verification: M1, M2, M3, O1, O2, O3, E1 `[auto]` (`click-all-browse`, `join-*`, `link-routes`); M1 and O3 `[vm]` for the real tab and window.

## FLOW-03: open a document or link of an event

```gherkin
Feature: Documents and links of a meeting
  Scenario: FLOW-03-M1 A Google document
    Given a meeting with a Google Doc listed under its row
    When the person clicks "Google Doc"
    Then the document opens in the Calendar app, as a new tab, already signed in

  Scenario: FLOW-03-M2 A page on another site
    Given a meeting with a link to github.com
    When the person clicks it
    Then it opens in the default browser

  Scenario: FLOW-03-M3 More than three links
    Given a meeting with five links
    Then three are listed and a quiet "+2 more" line follows
    And clicking "+2 more" opens the event in the Calendar app, where the person sees all of them

  Scenario: FLOW-03-O1 Unsafe or broken links are never listed or opened
    Given a description with `javascript:`, `file:///`, `mailto:` and "example.com/no-scheme" text
    Then none of them is listed, and a direct request to open one does nothing

  Scenario: FLOW-03-O2 Look-alike hosts
    Given links to google.com.example.com, notgoogle.com and evilgoogle.com
    Then they open in the default browser, never in the Calendar app

  Scenario: FLOW-03-O3 Very long address
    Given an address longer than 4096 characters
    Then it does not open; a long Google Docs address below the limit opens normally

  Scenario: FLOW-03-O4 The same link clicked again and again
    When the person clicks the same link several times within 2 seconds
    Then one tab opens; a different link still opens its own tab

  Scenario: FLOW-03-E1 The Calendar app is not set up
    Given a Google Doc link and no Calendar app
    When the person clicks the link
    Then the default browser opens it
```

Verification: all `[auto]` (`link-routes`, `open-link-clicks`, `unsafe-links-never-open`, `click-all-browse`, `menu-browse-0800`); M1 also `[vm]`.

## FLOW-04: open Google Calendar itself

```gherkin
Feature: Open Calendar Desk from the menu
  Scenario: FLOW-04-M1 The Calendar window is already open
    Given the Calendar window is on screen
    When the person chooses "Open Calendar Desk" (or presses ⌘O)
    Then that window comes to the front
    And the window count of the Calendar app stays 1 and no tab is reloaded

  Scenario: FLOW-04-M2 The Calendar app is not running
    When the person chooses "Open Calendar Desk"
    Then the Calendar app starts and its window opens

  Scenario: FLOW-04-O1 Ten fast clicks
    When the person chooses the item ten times in a row
    Then there is still one window and one process

  Scenario: FLOW-04-M3 Cold start comes to the front
    Given the Calendar app is not running and another app is in front
    When the person chooses "Open Calendar Desk"
    Then the app starts and, once its window is on screen, it is in front

  Scenario: FLOW-04-O2 Fast requests from a cold start
    Given the Calendar app is not running
    When ten requests with no page arrive at once
    Then the app starts once and has one window and one tab

  Scenario: FLOW-04-O3 Pages asked while the app is starting
    Given the app was started a moment ago and its window is not on screen yet
    When three different pages are asked
    Then after the app is up only the latest of them opens (one tab), once

  Scenario: FLOW-04-E1 No Calendar app
    Given the Calendar app is not set up or its connector is missing
    When the person chooses "Open Calendar Desk"
    Then the default browser opens calendar.google.com
```

Verification: M1, M2, M3, O1, O2, O3 `[auto]` for the decision (also `launch-gate-table`, `launch-gate-storm`) (`open-table`, `click-all-*`) and `[vm]` for the real window; E1 `[auto]`.

## FLOW-05: the Calendar window in every state

When a page or the Calendar is requested, Calendar Desk looks at the windows of the Calendar app and acts as follows. The list that macOS gives cannot tell a minimised window, a window on another desktop and the invisible leftover of a closed window apart (none has an "on screen" mark), so all three are treated as "may still have a window": Calendar Desk asks the app to open the page and brings it to the front, and never stops it.

| State | What Calendar Desk does | Stops the process? |
|---|---|---|
| Not running | Starts the app on that page (or just starts it) | no |
| Running, window on screen | With a page: asks the running app to open it in a new tab, brings it to the front. Without: brings it to the front | no |
| Running, window minimised | Asks the app to open the page or a window, brings it to the front; after 2 seconds, if there is still no window at all, restarts it | no, unless it ends up with no window at all |
| Running, window on another desktop | Same as minimised (macOS switches to that desktop when the app is brought to the front) | no, same |
| Running, window closed, process alive | Same as minimised: the page opens in a new window of the same process | no, same |
| Running, no window-sized window at all (hung or only helper windows) | Stops the app, then starts it on the page | yes, nothing visible is lost |
| Connector `firefoxpwa` missing | Default browser (REQ-BROWSE-10) | no |
| Calendar app not set up | Default browser (REQ-BROWSE-10) | no |

```gherkin
Feature: The Calendar window states
  Scenario: FLOW-05-M1 Window on screen
    Given the Calendar window is on screen on a tab the person is reading
    When a document link is clicked in the menu
    Then a new tab opens in that window and the tab being read is not reloaded
    And the process id of the Calendar app does not change

  Scenario: FLOW-05-O1 Window minimised
    Given the Calendar window is minimised to the Dock
    When the person clicks a meeting row
    Then the window comes back with the event, the process id does not change and there is one window

  Scenario: FLOW-05-O2 Window on another desktop
    Given the Calendar window is on another desktop
    When the person clicks a meeting row
    Then macOS shows that desktop with the window at the front, the process id does not change and there is one window

  Scenario: FLOW-05-O3 Window closed, process alive
    Given the person closed the window and the Calendar app is still running (its Dock icon shows a dot)
    When the person clicks a meeting row
    Then a window opens on the event and the process id does not change

  Scenario: FLOW-05-O4 Not running
    Given the Calendar app is not running
    When the person clicks a meeting row
    Then the app starts and shows the event

  Scenario: FLOW-05-O5 Quit and start again
    Given the person quit the Calendar app
    When the person clicks "Open Calendar Desk"
    Then the app starts again with one window

  Scenario: FLOW-05-E1 No window-sized window at all
    Given the Calendar process is running but has no window-sized window
    When the person clicks a meeting row
    Then Calendar Desk stops that process and starts the app on the page; no other process is touched

  Scenario: FLOW-05-E2 Connector missing or app not set up
    Given firefoxpwa is not installed
    When the person clicks a row, Join on a Meet call, or Open Calendar Desk
    Then the default browser opens the matching page and Calendar Desk stops nothing
```

Verification: the choice made in each state `[auto]` (`open-table`, `window-table`, `never-stop-an-app-with-a-window`); what the real app does `[vm]` (see "Real Calendar app checks" in the test cases file).

## FLOW-06: reading the menu

```gherkin
Feature: The menu
  Scenario: FLOW-06-M1 A normal day
    Given a calendar with meetings today and tomorrow, 09:00 now
    Then the menu shows "Today · <date>" with the running or upcoming meetings by start time, then "Tomorrow · <date>"
    And a meeting that finished earlier today is not listed

  Scenario: FLOW-06-M2 A meeting ends
    Given a meeting ends at 10:30
    Then at 10:29 it is listed and at 10:30 it is not

  Scenario: FLOW-06-M3 No more meetings today
    Given the last meeting of today ended at 17:00
    Then at 17:00 the Today section says "No more meetings today", the bar shows only the idle icon with the tooltip, and the umbrella is used until 19:00, then the moon until 05:00

  Scenario: FLOW-06-O1 All-day events
    Given a three-day event (1 to 3 December) and a one-day event tomorrow
    Then the three-day event is listed first under each of its days with "All day", and a click opens its start day

  Scenario: FLOW-06-O2 Many meetings
    Given 30 meetings today and 20 tomorrow
    Then all 50 are listed, in order, and each row opens its own event

  Scenario: FLOW-06-O3 Long and non-English titles
    Given a 120-character title and a title with accents and an emoji
    Then the menu cuts the first to 44 characters with "…", the menu bar to 16, and the second is shown whole

  Scenario: FLOW-06-O4 Empty calendar
    Given no events at all
    Then the menu says "No more meetings today" and "No meetings", the bar shows the idle icon, and Refresh Now, Open Calendar Desk, Settings & More… and Quit Calendar Desk are present

  Scenario: FLOW-06-O5 A meeting that began before midnight
    Given the clock is 00:10 and a meeting from 23:00 to 00:30 is running
    Then it is listed first under Today with the running mark, and the menu bar shows it with the minutes left

  Scenario: FLOW-06-E1 Loading, not connected, an error
    Given the first load has not finished, or failed
    Then the menu shows one plain line ("Loading…" or "⚠︎ " and a plain reason), Refresh Now, Open Calendar Desk, Settings & More… and Quit Calendar Desk
    And the line never shows a file path, an address or a raw error

  Scenario: FLOW-06-E2 Live updates paused
    Given Google refused the live requests three times
    Then the status line under the list says why in plain words and when Calendar Desk will try again, and the list still shows what was last loaded
```

Verification: M1, M2, M3, O1 to O5 `[auto]` (`menu-*`, `idle-icon`, `status-lines`); E1 and E2 `[auto]` (`status-line-plain`, `live-guard`, `status-lines`).

## Shared behaviour and constraints

- Everything Calendar Desk opens goes through two functions: `openInCalendarApp` and `openExternal`. Tests set `NEXTCAL_OPEN_LOG=<file>` and the page is written there instead of opened.
- The Calendar app is asked to open a page with `firefoxpwa site launch --direct-launch <site id> --url <page>`. The `--direct-launch` flag talks to the running instance; the profile setting `firefoxpwa.launchType = 1` makes that a new tab of the running window, and `firefoxpwa.linksTarget = 3` makes links inside the app open in new tabs.
- The Calendar app and Calendar Desk read the same Google sign-in, so a document opened in the Calendar app needs no second sign-in.
- Calendar Desk never shows an address, a path or a raw error in the menu.

## Open decisions

| ID | Question | Default used |
|---|---|---|
| DEC-BROWSE-01 | Should Zoom, Teams and other calls open in the Calendar app too? | No: default browser, so the call opens in the installed app. Google Meet opens in the Calendar app. |
| DEC-BROWSE-02 | Should the menu cap the number of meetings? | No cap; macOS scrolls. Links are capped at 3 per meeting. |
| DEC-BROWSE-03 | A multi-day all-day event: which week does a click open? | The week of its first day. |
| DEC-BROWSE-04 | Longest address that is opened | 4096 characters. |

## Verification note

Automated tests run on any Mac without the Calendar app, a Google account or a window: they check the pages that would be opened, the routing, the decision for each window state and the menu text. They cannot show that the real Calendar app opens a new tab, keeps the first tab, shows one window, comes back from minimised or from another desktop, or survives a quit and a restart. Those checks are listed in [test-cases-calendar-browsing.md](test-cases-calendar-browsing.md) as `[vm]` and run in a macOS test machine with the real Calendar app, signed out (the sign-in page still opens the address).

### How to verify

```sh
cd apps/macos                              # the Swift package; the commands below run from here
swift build -c release                      # 0 warnings
Tests/run.sh                                # every case below named in test-cases-calendar-browsing.md
../../scripts/check-repo.sh                 # links in these docs resolve

# one by one (nothing is opened; scratch settings folder)
export NEXTCAL_HOME=$(mktemp -d) NEXTCAL_TZ=Asia/Ho_Chi_Minh
.build/release/CalendarDesk --week-view-table    # page of each kind of event
.build/release/CalendarDesk --link-routes        # where each link goes, which get Join
.build/release/CalendarDesk --open-table         # what each window state does
NEXTCAL_ICS_FILE=../../shared/tests/fixtures/browse.ics NEXTCAL_NOW=2026-12-01T08:00:00+07:00 .build/release/CalendarDesk --click-all
NEXTCAL_OPEN_LOG=/tmp/open.log .build/release/CalendarDesk --open-link 'javascript:alert(1)'; cat /tmp/open.log
```
