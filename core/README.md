# CalendarDesk.Core (.NET 8)

The platform-independent core of Calendar Desk, rewritten in C# from the Mac app (`apps/macos/Sources/CalendarDesk`). Shared by the Windows app
(`apps/windows`, WPF) and the Linux app (GTK 4 / Gir.Core). No Windows-only or GTK APIs, no reflection, trim- and NativeAOT-friendly
(`IsAotCompatible`). **Consumers copy this folder read-only and never edit it**; the contract is `shared/tests/expected/*`, written by the Mac app.

```
core/
  CalendarDesk.Core/         class library (net8.0)
  CalendarDesk.Core.Tests/   xunit: reproduces the Mac golden files
```

Run the tests: `dotnet test core/CalendarDesk.Core.Tests`. They read `shared/tests/fixtures` and `shared/tests/expected`, the shared test contract
(found by walking up from the build folder, or set `CALENDAR_DESK_TEST_CONTRACT=<repo>/shared/tests`; the old name `CALENDAR_DESK_MAC_TESTS` also works). Every test makes up its meetings with
fake ICS files and a fixed clock; nothing touches the network (except the "address is never logged" check, which fails a lookup on a
`.invalid` host) or a real Google account.

## Public API (small on purpose)

| Type | What it does |
| --- | --- |
| `CoreContext` | the clock (`Clock`), time zone (`Zone`), 12/24 h (`Use24Hour`) and settings folder (`ConfigDir`). Build one per app; tests fix the clock. |
| `Ics`, `EventBuilder`, `Recurrence` | parse ICS text, expand RRULE/EXDATE/overrides, build `Event`s (`EventBuilder.Build`). |
| `Links` | Join rules for every call service (`CallProviders`, `FindJoinUrl`, `IsJoinUrl`, `CallServiceName`), document links that never become Join (`Extract`), where a link opens (`Route`: CalendarApp / Browser / Refuse), week-view pages (`WeekViewUrl`, `EventPageUrl`). |
| `Url` | small URL type used by the rules (`Parse` returns null for nonsense). |
| `Brand`, `Utm`, `BrandLinks` | the Manly Beach Labs links with their utm tags, accent colours. |
| `CalendarRegistry`, `CalendarChoices`, `AccountDiscovery`, `AccountLabels` | several accounts and calendars, ticks (`calendars.json`), same meeting once, links by account address. `FakeAccounts` = the `NEXTCAL_ICS_FILES`-style fake calendars for tests. |
| `ReminderEngine`, `ReminderSettings(+Store)`, `ReminderState(+Store)`, `ReminderKeys` | the reminder planner: lead times, snooze once, dismiss, after sleep, tray signal, full-screen card. Pure: give it a time, events, settings and the situation (`ReminderEnv`), get a `ReminderOutput`. |
| `MenuBuilder`, `MenuEntry`, `MenuText`, `BarLook`, `MenuFit`, `Plain` | the tray menu as a model (rows, actions, targets), the tooltip look, every status sentence. The UI maps `MenuEntry` to a native menu. |
| `Loader`, `IEventProvider`, `IcsProvider`, `FakeIcsFilesProvider`, `LiveException` | read events from providers in priority order; the live Google provider is written by each app (it needs the Calendar window's cookies) and plugs in as an `IEventProvider`. |
| `Formats`, `BarText` | menu times and ranges, `Short`, tooltip text cut by width (`BarText.Measure` can be replaced with real text measuring). |

A typical app loop: `Loader.Load(...)` -> `MenuBuilder.Build(...)` for the menu and `MenuBuilder.Look(...)` for the tooltip and icon,
`ReminderEngine.Evaluate(...)` every mark (`ReminderOutput.Next` says when to look again).

## Where it differs from the Mac app

* Menu key hints are stored as plain keys (`MenuEntry.Key`); the golden text renders them as the Mac's `⌘` shortcuts. Windows apps show Ctrl.
* `BarText.Estimate` replaces the Mac's menu-bar font measurement (fitted to the 21 truncation points in the goldens). Windows has no
  text beside the tray icon, so the text goes to the tooltip; apps may plug in a real measure.
* Not in the core (UI/OS work): Welcome and Settings texts, Calendar-window launch, login item, date icon, screens. Their goldens
  (`first-run-*`, `settings-text`, `clipping`, `dock-*`, `hook-*`, `install-script-*`, `gate-*`, `launch-*`, `window-table`, `open-table`,
  `live-guard`, `migration-*`) are Mac-specific or belong to each platform app.
