import SwiftUI
import Cocoa

// Calendar Desk: a menu bar companion for Google Calendar (see README.md).
//
// Command line (for tests and debugging):
//   CalendarDesk --dump            print the events of today and the next two days, then exit
//   CalendarDesk --menu            print the menu bar title and menu as text, then exit
//   CalendarDesk --open-calendar [url]   exercise the "open in the Calendar app" logic, then exit
//   CalendarDesk --setup-calendar-app [--dry-run]   set up the Calendar app (--dry-run only prints the steps and commands), then exit
//   CalendarDesk --check-requirements     say whether Homebrew, firefoxpwa and its runtime are there (looks only), then exit
//   CalendarDesk --setup-errors, --prep-run   Report a Problem… (the setup error per step, the preparation run twice)
//   CalendarDesk --report-rules / --report-scrub <file> [--out <file>] [--title T] [--name N] [--host H] [--user U] / --report-scrub-literals <file> [--text-only] / --report-pow / --report-limits   the report form's scrubber (rules table as JSON, one file scrubbed with its counts, a literals file), proof of work and the 40 000-line limit check, then exit
//   CalendarDesk --report-payload <fixture> / --report-text <fixture>   the report body (JSON) and the rows, report text and GitHub addresses of a shared/tests/fixtures/report-form-*.json scenario, then exit
//   CalendarDesk --report-send [note] [email]   send a sample report to NEXTCAL_REPORT_URL (a fake service) and print the line the form shows, then exit
//   CalendarDesk --report-crash-marker <folder>   play start, clean quit and crash with the after-crash marker code (never the real marker), then exit
//   CalendarDesk --first-run-text         print every visible string of the Welcome window per stage, with word counts, then exit
//   CalendarDesk --status-lines           print every status sentence of the menu with its length, then exit
//   CalendarDesk --clipping               measure every text of the Welcome and Settings windows against its box (CLIPPED = cut off), then exit
//   CalendarDesk --settings-text          print every visible string of the Settings & More page with its word count, then exit
//   CalendarDesk --print-install-script   print the script the Welcome window opens in Terminal, then exit
//   CalendarDesk --update-icon     draw today's date on the Calendar app's icon, then exit
//   CalendarDesk --date-icon-png DIR  draw the date icon (light and dark, 1024 and 64 px) for 2 December 2026 into DIR, then exit
//   CalendarDesk --date-icon-check  measure the date icon (band hue, distance from Google's colours, readability at 32 px, PNG hashes), then exit
//   CalendarDesk --live-sim <polls> [seconds] [timer|menu]   play the live-mode safeguards with fake HTTP statuses, then exit
//   CalendarDesk --offline-sim "<steps>"                  play start, refresh, waiting and feed changes through the real gate and MenuData, then exit
//   CalendarDesk --week-view-table / --link-routes / --join-table / --open-table   print what a click opens, where links go, what each window state does, then exit
//   CalendarDesk --click-all       click every row, Join button and link of the menu (nothing is opened; set NEXTCAL_OPEN_LOG is done by the mode), print what each opens, then exit
//   CalendarDesk --open-link <url> do what a click on that link does (use with NEXTCAL_OPEN_LOG), then exit
//   CalendarDesk --quit            quit the running copy and exit (the Calendar window's Quit uses it)
//   CalendarDesk --minimal-menu / --login-approval-text   print the small menu of Settings and Welcome / the login approval note, then exit
//   CalendarDesk --reminder-preview DIR   draw the proposed reminder notice, menu bar signal, full-screen reminder and settings (light and dark) into DIR, then exit
//   CalendarDesk --accounts-discover / --calendar-choices / --calendars-sim "untick Name; tick Name" / --add-account-route   print what the several-accounts code decides (fake accounts, no network), then exit
//   CalendarDesk --notice-corner-check   build the real notice panel (1 and 2 meetings) and check that it is clear outside its rounded corners, then exit
//   CalendarDesk --install-engine [--from <dmg or Firefox.app>] / --engine-status / --engine-table / --engine-pure-table / --engine-switch-table / --engine-fetch-due / --engine-seal-check <file> / --engine-loader-script <site id>   the passkey engine (Mozilla's Firefox), then exit
//   CalendarDesk --native-arch-table   print how Calendar Desk and its Calendar window avoid Rosetta on Apple silicon, then exit
//   CalendarDesk --brand-links     print every link to Manly Beach Labs the app can open (with its utm_ tags), then exit
//
// Environment (tests): NEXTCAL_ICS_FILES="path|Calendar|address|#rrggbb[|calendar id];..." loads fake accounts (overrides NEXTCAL_ICS_FILE), NEXTCAL_FAKE_ACCOUNTS="200:a@example.com,200:b@example.org,401" fakes the account discovery,
//                      NEXTCAL_ICS_FILE=<path or url> uses only that ICS source,
//                      NEXTCAL_NOW=<ISO 8601> fakes the current time, NEXTCAL_TZ=<zone id> fixes the time zone, NEXTCAL_DEBUG=1 logs the status item frame,
//   CalendarDesk --passkey-question-preview a|b|stillopen   show the passkey restart question (or the "did not close" window) for pictures, then exit
//                      NEXTCAL_APPEARANCE=dark|light fixes the app's own appearance (evidence pictures; the Mac's setting is untouched)
//                      NEXTCAL_SCREEN_HEIGHT=<pt> the height the menu must fit in, NEXTCAL_MENU_ROWS=item,event,header,separator[,margin] fixes its row heights
//                      (otherwise measured on this Mac; the tests use 21,28,22,8), NEXTCAL_MENU_FIT=1 makes --menu print the planned height,
//                      NEXTCAL_OPEN_REPORT=error|menu|feedback|feedback-chooser|after-crash-prompt|view:<file> opens that report window right after the app starts (GUI only; evidence pictures; view:app.log opens the form and that file's View window),
//                      NEXTCAL_FAKE_SETUP_FAIL=<profile|site|settings|first-start|engine> fails that setup step at its start (use with NEXTCAL_OPEN_REPORT=error),
//                      NEXTCAL_REPORT_URL=<address> replaces the report service address (tests), NEXTCAL_REPORT_URL_OUT=<file> gets the GitHub address instead of the browser opening it,
//                      NEXTCAL_HOME=<folder> keeps settings there instead of ~/.config/manly-calendar,
//                      NEXTCAL_OPEN_LOG=<file> appends the URL of every page the app would open instead of opening it, NEXTCAL_ALLOW_CAPTURE=1 lets screenshots see the reminder panels,
//                      NEXTCAL_FAKE_DEPS=ready|missing|missing:brew,clt,firefoxpwa,runtime forces the requirements check, NEXTCAL_FAKE_SESSION=<file> fakes a Google sign-in while the file exists,
//                      NEXTCAL_FAKE_WELCOME=<stage>[:<detail>] opens the Welcome window at that stage (see FirstRunWindow.applyFakeStage; runs no real installer), NEXTCAL_FAKE_ADMIN=cancel|sudo answers macOS's password window,
//                      NEXTCAL_FAKE_HTTP_STATUS=401,401,200 gives each live poll a fake answer (no network), NEXTCAL_NO_LOGIN_ITEM=1 never registers the app as a login item, NEXTCAL_PWA_DIR=<folder> / NEXTCAL_APPS_DIR=<folder> / NEXTCAL_ENGINE_DIR=<folder> (NEXTCAL_ENGINE_FETCH=1 allows the background fetch with NEXTCAL_HOME set) / NEXTCAL_FIREFOXPWA=<path> / NEXTCAL_BREW=<path> point the Calendar app code at scratch folders.

NativeArch.relaunchNativelyIfTranslated()   // on Apple silicon, never through Rosetta: its Calendar window would be too (NativeArch.swift)
TestEnvironment.apply(info: Bundle.main.infoDictionary, bundleID: Bundle.main.bundleIdentifier)   // test builds only (Updates.swift)

if let tz = ProcessInfo.processInfo.environment["NEXTCAL_TZ"], let zone = TimeZone(identifier: tz) { NSTimeZone.default = zone }   // tests: fixed time zone
BundledFirefoxPWA.exportForChildren()   // our own firefoxpwa (Contents/Helpers) needs to be told where its files are

// CalendarDesk --migrate-test <old folder> <new folder>: runs the one-time copy from the early build's folder, prints what it copied
if let i = CommandLine.arguments.firstIndex(of: "--migrate-test") {
    let a = Array(CommandLine.arguments.dropFirst(i + 1))
    guard a.count == 2 else { print("usage: --migrate-test <old folder> <new folder>"); exit(2) }
    let copied = LegacyMigration.copyFolderOnce(from: URL(fileURLWithPath: a[0]), to: URL(fileURLWithPath: a[1]))
    print(copied.isEmpty ? "copied: nothing" : "copied: " + copied.joined(separator: ", "))
    exit(0)
}
if CommandLine.arguments.contains("--config-dir") {   // for the tests; with --launch it does what the app does at launch (the one-time copy)
    if CommandLine.arguments.contains("--launch") { Config.prepareForLaunch() }
    print(Config.dir.path); exit(0)
}

// The passkey engine (Mozilla's own Firefox): see PasskeyEngine.swift and docs/spec-passkey-engine.md
if CommandLine.arguments.contains("--dock-hook-bundle-test") {   // the boot script follows the bundle id (a copy with another id must reach only itself)
    for id in ["com.manlybeachlabs.calendar", "com.example.test-copy"] {
        let l = DockIcon.script(bundleID: id).split(separator: "\n").filter { $0.contains("BUNDLE_ID =") }
        print("\(id): \(l.map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: " | "))")
    }
    exit(0)
}
if let i = CommandLine.arguments.firstIndex(of: "--engine-check-app") {   // the signature check on one Firefox.app (program only, resources not judged)
    let a = URL(fileURLWithPath: CommandLine.arguments.dropFirst(i + 1).first ?? "")
    print("mozilla requirement: \(Engine.satisfiesMozillaRequirement(a) ? "met" : "NOT met")"); exit(0)
}
if CommandLine.arguments.contains("--update-settings-table") { CoverageTables.updateSettingsTable().forEach { print($0) }; exit(0) }
if CommandLine.arguments.contains("--session-table") { CoverageTables.sessionTable().forEach { print($0) }; exit(0) }
if CommandLine.arguments.contains("--engine-table") { EngineTables.table().forEach { print($0) }; exit(0) }
if CommandLine.arguments.contains("--native-arch-status") {   // after the native start: how this process runs, and what a program it starts runs as
    var u = utsname(); uname(&u)
    let machine = withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    print("Calendar Desk: \(machine), through Rosetta: \(NativeArch.isTranslated ? "yes" : "no"), Apple silicon: \(NativeArch.isAppleSilicon ? "yes" : "no")")
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/uname"); p.arguments = ["-m"]; NativeArch.prefer(p)
    let pipe = Pipe(); p.standardOutput = pipe; try? p.run(); p.waitUntilExit()
    print("a program it starts: " + (String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
    exit(0)
}
if CommandLine.arguments.contains("--apply-starter") {   // tests (scratch folders): which firefoxpwa is used, then the app file's starter as Calendar Desk writes it at its start
    print("firefoxpwa: \(firefoxPWAPath() ?? "none")")
    Engine.applyStarter()
    exit(0)
}
if CommandLine.arguments.contains("--native-arch-table") { NativeArch.table().forEach { print($0) }; exit(0) }
if CommandLine.arguments.contains("--engine-start-table") { EngineTables.startTable().forEach { print($0) }; exit(0) }
if CommandLine.arguments.contains("--engine-pure-table") { EngineTables.pureTable().forEach { print($0) }; exit(0) }
if CommandLine.arguments.contains("--engine-fetch-due") { EngineCommands.fetchDue().forEach { print($0) }; exit(0) }
if CommandLine.arguments.contains("--engine-switch-table") { EngineSwitchTables.table().forEach { print($0) }; exit(0) }   // passkeys after an update
if CommandLine.arguments.contains("--engine-status") { EngineCommands.status().forEach { print($0) }; exit(0) }
if let i = CommandLine.arguments.firstIndex(of: "--engine-seal-check") { EngineCommands.sealFile(args: Array(CommandLine.arguments.dropFirst(i + 1))).forEach { print($0) }; exit(0) }
if let i = CommandLine.arguments.firstIndex(of: "--engine-loader-script") {
    print(engineLoaderScript(siteID: CommandLine.arguments.dropFirst(i + 1).first ?? "SITE", firefoxpwa: firefoxPWAPath() ?? "/opt/homebrew/bin/firefoxpwa", bundleID: Requirements.bundleID), terminator: "")
    exit(0)
}
if let i = CommandLine.arguments.firstIndex(of: "--engine-dump-file") {   // the content of one of our three files (tests compare it with firefoxpwa's)
    let f = CommandLine.arguments.dropFirst(i + 1).first ?? ""
    FileHandle.standardOutput.write(Data((Engine.ourFiles.first { $0.path == f }?.content ?? "").utf8)); exit(0)
}
if CommandLine.arguments.contains("--install-engine") { exit(EngineCommands.install(args: CommandLine.arguments)) }

if CommandLine.arguments.contains("--brand-links") {
    for l in BrandLinks.all { print("\(l.id)  \(l.url.absoluteString)" + (l.followsConvention ? "" : "  [BREAKS THE CONVENTION]")) }
    exit(0)
}

// CalendarDesk --live-sim <polls> [seconds between polls, default 300] [timer|menu]
// Plays the live-mode safeguards without any network: NEXTCAL_FAKE_HTTP_STATUS="401,401,401,200" gives the answer of each
// live poll; NEXTCAL_HOME holds the pause (and a saved private address, if the scenario has one). Prints one line per trigger.
if let i = CommandLine.arguments.firstIndex(of: "--live-sim") {
    let args = Array(CommandLine.arguments.dropFirst(i + 1))
    let polls = Int(args.first ?? "") ?? 10, step = TimeInterval(args.dropFirst().first ?? "") ?? 300
    let trigger: RefreshGate.Trigger = args.dropFirst(2).first == "menu" ? .menuOpen : .timer
    var gate = RefreshGate()
    let clock = DateFormatter(); clock.dateFormat = "HH:mm:ss"; clock.timeZone = TimeZone(identifier: "UTC")
    for k in 0..<polls {
        simClockOffset = Double(k) * step
        let t = "+" + clock.string(from: Date(timeIntervalSince1970: simClockOffset))
        guard gate.allow(k == 0 ? .start : trigger, at: now()) else { print("\(t) \(trigger == .menuOpen ? "menu " : "timer") skipped: the last poll is less than a minute old"); continue }
        FakeHTTP.last = nil
        let (from, to) = window()
        let r = loadEvents(from: from, to: to)
        let g = LiveGuardStore.load()
        let asked = FakeHTTP.last.map { "live asked: \($0)" } ?? "live not asked"
        print("\(t) \(trigger == .menuOpen ? "menu " : "timer") \(asked); source: \(r.source ?? "none"); failures: \(g.failures); paused: \(g.isPaused(at: now()) ? "yes" : "no"); line: \(r.problem ?? "(none)")")
    }
    exit(0)
}

if CommandLine.arguments.contains("--dump") {
    let (from, to) = window()
    let r = loadEvents(from: from, to: to)
    for e in r.errors { print("error: \(e)") }
    print("source: \(r.source ?? "none"), events: \(r.events?.count ?? 0)")
    let df = DateFormatter(); df.dateFormat = "EEE yyyy-MM-dd HH:mm"
    let tf = DateFormatter(); tf.dateFormat = "HH:mm"
    for e in r.events ?? [] {
        let when = e.allDay ? df.string(from: e.start).prefix(14) + "all-day" : df.string(from: e.start) + "-" + tf.string(from: e.end)
        print("\(when)  \(e.title)" + (e.joinURL.map { "  [join: \($0.host ?? "?")]" } ?? "") + (e.account.isEmpty ? "" : "  {\(e.calendarName) · \(e.account)\(e.response == .none ? "" : " · " + e.response.rawValue)\(e.eventType == "default" ? "" : " · " + e.eventType)}"))
        for l in e.links { print("    - \(l.title) <\(l.url.host ?? "")> (\(l.symbol))") }
    }
    exit(0)
}

// CalendarDesk --quit: started by the Calendar window's Quit (open -g -n -b ... --args --quit). Quits the running copy at once, shows nothing.
if CommandLine.arguments.contains("--quit") { quitOtherCopies(); exit(0) }
if CommandLine.arguments.contains("--minimal-menu") { _ = NSApplication.shared; MinimalMenu.outline().forEach { print($0) }; exit(0) }   // the small menu of Settings and Welcome, as text
if CommandLine.arguments.contains("--login-approval-text") {   // the Open at login approval note per macOS version, and its button
    for v in [13, 14, 15, 26] { print("macOS \(v): \(LoginItem.approvalText(osMajor: v))") }
    print("button: \(LoginItem.approvalButton) -> \(LoginItem.approvalURL)")
    print("checkbox while approval is needed: off (never mixed)")
    exit(0)
}

let app = NSApplication.shared
// NEXTCAL_APPEARANCE=dark|light (developers only): the app's own appearance for evidence pictures, without changing the Mac's setting
switch ProcessInfo.processInfo.environment["NEXTCAL_APPEARANCE"] { case "dark": app.appearance = NSAppearance(named: .darkAqua); case "light": app.appearance = NSAppearance(named: .aqua); default: break }
app.setActivationPolicy(.accessory)
// Evidence pictures: the passkey restart question (a: the default words, b: the other version) or the "did not close" window, shown
// as people see it; prints the button pressed, then exit. Nothing is restarted.
if let i = CommandLine.arguments.firstIndex(of: "--passkey-question-preview") {
    let v = i + 1 < CommandLine.arguments.count ? CommandLine.arguments[i + 1] : "a"
    let a = v == "stillopen" ? EngineRestart.stillOpen() : EngineRestart.question(PasskeyQuestion.pick(v))
    app.activate(ignoringOtherApps: true)
    print(a.runModal() == .alertFirstButtonReturn ? "first button" : "second button"); exit(0)
}
let delegate = AppDelegate()
app.delegate = delegate

if let i = CommandLine.arguments.firstIndex(of: "--open-calendar") {
    let url = CommandLine.arguments.dropFirst(i + 1).first.flatMap { URL(string: $0) }
    openInCalendarApp(url) { exit(0) }
    RunLoop.current.run(until: Date().addingTimeInterval(30))
    exit(0)
}
if let i = CommandLine.arguments.firstIndex(of: "--gate-sim") { GateTables.sim(CommandLine.arguments.dropFirst(i + 1).first ?? "-"); exit(0) }
if CommandLine.arguments.contains("--gate-cleanup") { gateCleanup(); exit(0) }   // what launch and quit do (tests)
if CommandLine.arguments.contains("--gate-table") { GateTables.table().forEach { print($0) }; exit(0) }
if CommandLine.arguments.contains("--window-table") {   // the Calendar-window decision on fixed window lists (no real windows are read)
    func win(_ w: Double, _ h: Double, onscreen: Bool?, layer: Int = 0, alpha: Double = 1, pid: Int = 7) -> [String: Any] {
        var d: [String: Any] = [kCGWindowOwnerPID as String: pid, kCGWindowLayer as String: layer, kCGWindowAlpha as String: alpha,
                                kCGWindowBounds as String: CGRect(x: 0, y: 0, width: w, height: h).dictionaryRepresentation]
        if let o = onscreen { d[kCGWindowIsOnscreen as String] = o }
        return d
    }
    let cases: [(String, [[String: Any]])] = [
        ("on screen", [win(1200, 800, onscreen: true)]),
        ("on screen, plus a helper strip", [win(1800, 39, onscreen: nil), win(1200, 800, onscreen: true)]),
        ("minimised or on another desktop", [win(1200, 800, onscreen: nil)]),
        ("closed window leftover (looks the same)", [win(500, 500, onscreen: nil)]),
        ("closed window leftover, zero area", [win(0, 0, onscreen: nil)]),
        ("tiny helper window only", [win(1800, 39, onscreen: true), win(150, 150, onscreen: true)]),
        ("invisible (alpha 0) window", [win(1200, 800, onscreen: true, alpha: 0)]),
        ("menu or panel layer only", [win(1200, 800, onscreen: true, layer: 25)]),
        ("another app's window", [win(1200, 800, onscreen: true, pid: 99)]),
        ("no windows at all", []),
    ]
    for (name, list) in cases {
        let st = calendarWindowState(list, pid: 7)
        let a = calendarAppPlan(st, hasURL: true), b = calendarAppPlan(st, hasURL: false)
        print("\(name): \(st.rawValue) | with link: stop=\(a.stopFirst) launch=\(a.launchAlways) recheck=\(a.recheckAfter) | no link: stop=\(b.stopFirst) launch=\(b.launchAlways) recheck=\(b.recheckAfter)")
    }
    exit(0)
}
if CommandLine.arguments.contains("--week-view-table") { BrowseTables.weekViews().forEach { print($0) }; exit(0) }
if CommandLine.arguments.contains("--join-table") { BrowseTables.joinTable().forEach { print($0) }; exit(0) }
if CommandLine.arguments.contains("--link-routes") { BrowseTables.linkRoutes().forEach { print($0) }; exit(0) }
if CommandLine.arguments.contains("--prep-table") { CalendarPrep.table().forEach { print($0) }; exit(0) }   // the early preparation of the Calendar window
// Report a Problem… (docs/spec-report-problem.md): the filter and the report text against the shared goldens, and the setup errors
let reportArgs: (String) -> [String]? = { flag in CommandLine.arguments.firstIndex(of: flag).map { Array(CommandLine.arguments.dropFirst($0 + 1)) } }
if let a = reportArgs("--report-scrub") { print(ReportTestModes.scrub(a)); exit(0) }
if CommandLine.arguments.contains("--report-rules") { print(Scrubber.rulesJSON()); exit(0) }
if CommandLine.arguments.contains("--report-pow") { print(ReportTestModes.pow()); exit(0) }
if let a = reportArgs("--report-crash-marker") { print(ReportTestModes.crashMarker(a)); exit(0) }
if let a = reportArgs("--report-send") { print(ReportTestModes.send(a)); exit(0) }
if let a = reportArgs("--report-payload") { print(ReportTestModes.fixture(a, text: false), terminator: ""); exit(0) }
if let a = reportArgs("--report-text") { print(ReportTestModes.fixture(a, text: true), terminator: ""); exit(0) }
if let a = reportArgs("--report-scrub-literals") { print(ReportTestModes.scrubLiterals(a), terminator: ""); exit(0) }
if CommandLine.arguments.contains("--report-limits") { print(ReportTestModes.limits()); exit(0) }
if CommandLine.arguments.contains("--install-route-check") {   // Install with the test hook or in an isolated copy (golden: install-route)
    for fake in [nil, SetupStep.engine, SetupStep.site] as [SetupStep?] { for iso in [false, true] { for term in [false, true] {
        print("fake=\(fake?.rawValue ?? "none") isolated=\(iso) terminal=\(term) -> \(Requirements.installRoute(fake: fake, isolated: iso, terminal: term))")
    } } }
    let home = ProcessInfo.processInfo.environment["NEXTCAL_HOME"] ?? "(unset)"
    print("isolated now: \(Requirements.isolated)")
    print("cache: " + Requirements.cacheDir.path.replacingOccurrences(of: home, with: "$NEXTCAL_HOME"))
    let script = Requirements.installScript(items: Requirement.allCases)
    print("script cache line: " + (script.split(separator: "\n").first { $0.hasPrefix("CACHE=") }.map(String.init) ?? "missing").replacingOccurrences(of: home, with: "$NEXTCAL_HOME"))
    print("script mentions the real caches: \(script.contains("Library/Caches"))")
    exit(0)
}
if CommandLine.arguments.contains("--setup-errors") { SetupErrorTables.lines().forEach { print($0) }; exit(0) }
if CommandLine.arguments.contains("--prep-run") {
    // it writes setup.log and the app log: never into the real settings folder
    if ProcessInfo.processInfo.environment["NEXTCAL_HOME"].map({ $0.isEmpty }) ?? true { print("--prep-run needs NEXTCAL_HOME (a scratch folder); nothing was run"); exit(2) }
    SetupErrorTables.prepRun().forEach { print($0) }; exit(0) }   // runs the early preparation twice (no window); use with NEXTCAL_FIREFOXPWA and NEXTCAL_FAKE_SETUP_FAIL
if CommandLine.arguments.contains("--launch-table") { CalendarWindowFlowTables.launchTable().forEach { print($0) }; exit(0) }
if CommandLine.arguments.contains("--rename-table") { CalendarWindowFlowTables.renameTable().forEach { print($0) }; exit(0) }
if CommandLine.arguments.contains("--open-table") { BrowseTables.openTable().forEach { print($0) }; exit(0) }
if let i = CommandLine.arguments.firstIndex(of: "--open-link") {   // the click on a document link: with NEXTCAL_OPEN_LOG it only records where it would go
    if let u = CommandLine.arguments.dropFirst(i + 1).first.flatMap({ URL(string: $0) }) { openLinkURL(u) }
    exit(0)
}
if CommandLine.arguments.contains("--print-admin-script") { print(AdminSteps.rootScript(user: "someone"), terminator: ""); exit(0) }   // the administrator steps (root), to read
if CommandLine.arguments.contains("--print-install-script") { print(Requirements.installScript(items: Requirements.missing()), terminator: ""); exit(0) }
if CommandLine.arguments.contains("--bundled-firefoxpwa-table") {   // the variables our own firefoxpwa gets, and the app file's starter with them
    let helpers = "/Applications/Calendar Desk.app/Contents/Helpers", data = "/Applications/Calendar Desk.app/Contents/Resources/firefoxpwa"
    for bin in [helpers + "/firefoxpwa", "/opt/homebrew/bin/firefoxpwa", "/usr/local/bin/firefoxpwa"] {
        let e = BundledFirefoxPWA.environment(bin: bin, helpers: helpers, dataDir: data)
        print("\(bin): " + (e.isEmpty ? "no variables" : e.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " ")))
    }
    for (b, h) in [(true, true), (true, false), (false, true), (false, false)] {   // ours whenever the app carries it, whatever Homebrew's version or processor
        print("ours there: \(b ? "yes" : "no"), Homebrew's there: \(h ? "yes" : "no"): \(pickFirefoxPWA(hasBundled: b, hasHomebrew: h).rawValue)")
    }
    print("-- starter with our firefoxpwa")
    print(engineLoaderScript(siteID: "SITE", firefoxpwa: helpers + "/firefoxpwa", bundleID: "com.manlybeachlabs.calendar",
                             env: BundledFirefoxPWA.environment(bin: helpers + "/firefoxpwa", helpers: helpers, dataDir: data)), terminator: "")
    exit(0)
}
if CommandLine.arguments.contains("--check-requirements") {
    let m = Requirements.missing()
    print(m.isEmpty ? "ready" : "missing: " + m.map { $0.rawValue }.joined(separator: ", ")); exit(m.isEmpty ? 0 : 1)
}
if CommandLine.arguments.contains("--welcome-transitions") {   // what the Welcome window shows while the install script runs and after it ends
    for (name, seen, running, secs) in [("script running", true, true, 40.0), ("script ended, something still missing", true, false, 40), ("Terminal never started the script, 10 s", false, false, 10),
                                        ("Terminal never started the script, 31 s", false, false, 31)] {
        for low in [false, true] {
            let n = stageAfterWaiting(missing: true, scriptSeen: seen, scriptRunning: running, secondsSinceClick: secs, lowSpace: low)
            print("\(name)\(low ? ", disk nearly full" : ""): \(n?.rawValue ?? "keep waiting")")
        }
    }
    // the password explanation (its own line, apart from the status): every install state while Apple's tools or Homebrew are missing, never otherwise
    for (what, missing) in [("everything missing", Requirement.allCases), ("Apple's tools only", [Requirement.clt, .firefoxpwa]), ("Homebrew only", [Requirement.brew, .runtime]),
                            ("only firefoxpwa and the engine", [Requirement.firefoxpwa, .runtime]), ("only the engine", [Requirement.runtime])] {
        for (state, stage, failure) in [("first time", WelcomeStage.install, nil), ("after the password window was cancelled", .installFailed, "admin-cancelled"),
                                        ("after a failure", .installFailed, "brew"), ("after the setup was stopped", .installFailed, "stopped")] as [(String, WelcomeStage, String?)] {
            let l = Strings.look(stage, missing: missing, failure: failure)
            print("password explanation, \(what), \(state): \(l.why ?? "absent") | status: \(l.line ?? "-")")
        }
    }
    // an Intel Mac: Homebrew's install asks with sudo in this window's password box, so the line says that instead of "never sees it"
    for (what, missing) in [("Intel Mac, everything missing", Requirement.allCases), ("Intel Mac, Apple's tools only", [Requirement.clt, .firefoxpwa]), ("Intel Mac, Homebrew only", [Requirement.brew, .runtime])] {
        for (state, failure) in [("first time", nil), ("after the password window was cancelled", "admin-cancelled")] as [(String, String?)] {
            print("password explanation, \(what), \(state): \(Strings.passwordWhy(missing, intel: true) ?? "absent") | status: \(failure.map { Strings.failureLine($0) } ?? Strings.installLine)")
        }
    }
    // the window's own check: a very short script leaves only its "started" marker by the time the window looks (2 s after the click)
    for (what, running, started) in [("short script, ended before the first check (started marker left)", false, true), ("Terminal not started yet (no marker at all)", false, false)] {
        let seen = installerSeen(before: false, running: running, startedMarker: started)
        print("\(what), 3 s: \(stageAfterWaiting(missing: true, scriptSeen: seen, scriptRunning: running, secondsSinceClick: 3, lowSpace: false)?.rawValue ?? "keep waiting")")
    }
    print("script ended, everything installed: \(stageAfterWaiting(missing: false, scriptSeen: true, scriptRunning: false, secondsSinceClick: 40, lowSpace: false)!.rawValue)")
    // low space: the window waits while the disk is full and goes back to the install stage by itself (no "Check again")
    for low in [true, false] { print("lowSpace, disk nearly full \(low ? "yes" : "no"): \(stageAfterLowSpace(lowSpace: low)?.rawValue ?? "keep waiting")") }
    // the waiting note follows the script's step marker (the script writes the raw value of the step it starts)
    for (marker, items) in [(nil, Requirement.allCases), ("clt", Requirement.allCases), ("clt-window", Requirement.allCases), ("brew", Requirement.allCases), ("runtime", Requirement.allCases), ("brew", [Requirement.firefoxpwa, .runtime]), ("runtime", [Requirement.runtime])] as [(String?, [Requirement])] {
        print("waiting, marker \(marker ?? "(none)"), items \(items.map { $0.rawValue }.joined(separator: ",")): \(waitingStepNote(marker: marker, items: items) ?? Strings.waitingNoStep)")
    }
    // a reopen of Calendar Desk (the Calendar window's hello at its start) keeps a sign-in or a setup under way as it is
    print("reopen keeps the stage: " + WelcomeStage.allCases.filter { keepsGoingOnReopen($0) }.map { $0.rawValue }.joined(separator: ", "))
    // the first stage the window opens at ("Sign In Again…" always opens the sign-in, even with an old cookie on disk)
    for (what, force, connected, missing, dmg) in [("signed in, normal open", false, true, false, false), ("sign-in-again with a stale cookie", true, true, false, false),
                                                  ("sign-in-again, tools removed meanwhile", true, true, true, false), ("not signed in, tools ready", false, false, false, false),
                                                  ("tools missing", false, false, true, false), ("running from the disk image, tools missing", false, false, true, true),
                                                  ("running from the disk image, signed in", false, true, false, true)] {
        print("\(what): \(welcomeStartStage(forceSignIn: force, connected: connected, privateAddress: false, missing: missing, scriptRunning: false, lowSpace: false, fromDiskImage: dmg).rawValue)")
    }
    // a stale cookie is not a sign-in; a different one is
    for (what, fp, stale) in [("same cookie as before", "a", "a"), ("a new cookie", "b", "a"), ("no cookie before", "b", nil)] as [(String, String, String?)] {
        print("after sign-in-again, \(what): \(welcomeConnected(cookiePresent: true, fingerprint: fp, stale: stale) ? "signed in" : "still signed out")")
    }
    // where the app runs from
    for (path, ro) in [("/Volumes/Calendar Desk/Calendar Desk.app", true), ("/Volumes/Macintosh HD/Applications/Calendar Desk.app", false), ("/private/var/folders/x/AppTranslocation/ABC/d/Calendar Desk.app", true),
                       ("/Applications/Calendar Desk.app", false)] {
        print("runs from \(path): \(runsFromDiskImage(path: path, volumeReadOnly: ro) ? "move first" : "fine")")
    }
    // done: one button "Done" (Return closes the window); nothing closes it by itself
    let done = Strings.look(.done, missing: [])
    print("done: button \"\(done.button ?? "none")\" (Return), the window stays until it is clicked")
    exit(0)
}
if CommandLine.arguments.contains("--r3f-lines") {   // the two pure decisions, one golden line each
    for (other, mine) in [(true, false), (true, true), (false, true), (false, false)] {
        print("handover: other from \(other ? "disk image" : "Applications"), this one from \(mine ? "disk image" : "Applications"): \(launchHandover(otherFromDiskImage: other, selfFromDiskImage: mine).rawValue)")
    }
    for (what, fp, stale, live) in [("same cookie, no live read", "a", "a", false), ("same cookie, live read ok", "a", "a", true), ("new cookie, no live read", "b", "a", false)] as [(String, String, String?, Bool)] {
        print("sign-in-again, \(what): \(welcomeConnected(cookiePresent: true, fingerprint: fp, stale: stale, liveReadOK: live) ? "signed in" : "still signed out")")
    }
    for apple in [true, false] { print("button, waiting\(apple ? " at Apple's step" : " at another step"): \(Strings.look(.waiting, missing: Requirement.allCases, appleStep: apple).button ?? "none")") }
    print("sign-in-again, no cookie, live read ok: \(welcomeConnected(cookiePresent: false, fingerprint: nil, stale: "a", liveReadOK: true) ? "signed in" : "still signed out")")
    exit(0)
}
if let i = CommandLine.arguments.firstIndex(of: "--setup-pty-test"), i + 1 < CommandLine.arguments.count {   // runs a script in the window's pseudo-terminal without any window (tests)
    let runner = SetupRunner.shared
    var asked = 0
    let cancelAfter = Double(ProcessInfo.processInfo.environment["PTY_TEST_CANCEL_AFTER"] ?? "")
    runner.onExit = { code, cancelled in
        print("exit status \(code)\(cancelled ? " (cancelled)" : "")")
        print("password asked for: \(asked) time(s); the typed word is in the pane: \(runner.console.text.contains("hunter2") ? "YES" : "no")")
        print("machine lines in the pane: \(runner.console.text.contains("@@") ? "YES" : "no")")
        print("state: done \(runner.state.done.map { $0.rawValue }.sorted().joined(separator: ",")), current \(runner.state.current?.rawValue ?? "-"), failure \(runner.state.failure ?? "-"), overall \(runner.state.overallPercent) %")
        print("--- pane\n" + runner.console.text)
        exit(0)
    }
    do { try runner.start(script: CommandLine.arguments[i + 1], items: Requirement.allCases) } catch { print("could not start: \(error)"); exit(1) }
    Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in if runner.wantsHiddenLine { asked += 1; runner.send("hunter2") } }
    if let c = cancelAfter { DispatchQueue.main.asyncAfter(deadline: .now() + c) { runner.cancel() } }
    RunLoop.main.run()
}
if CommandLine.arguments.contains("--i1-lines") {   // the pure parts of the setup inside the window: console text, machine lines, progress
    func show(_ s: String) -> String { s.replacingOccurrences(of: "\n", with: "⏎") }
    var b = ConsoleBuffer(); b.feed("one\r\ntwo\n"); print("lf and crlf end lines: [\(show(b.text))]")
    b = ConsoleBuffer(); b.feed("Downloading 10 %\rDownloading 50 %\rDone       "); print("carriage return rewrites the line: [\(show(b.text))]")
    b = ConsoleBuffer(); b.feed("abc\u{08}\u{08}X"); print("backspace steps back: [\(show(b.text))]")
    b = ConsoleBuffer(); b.feed("\u{1B}[1;32mgreen\u{1B}[0m \u{1B}[?25lhidden\u{1B}[?25h \u{1B}]0;title\u{07}ok"); print("ansi removed: [\(show(b.text))]")
    b = ConsoleBuffer(); b.feed("abcdef\r\u{1B}[Kxy"); print("erase line: [\(show(b.text))]")
    b = ConsoleBuffer(); let euro = Array("€ é".utf8); b.feed(Data(euro[0..<1])); b.feed(Data(euro[1..<2])); b.feed(Data(euro[2...])); print("utf-8 split in reads: [\(show(b.text))]")
    b = ConsoleBuffer(); let e = Array("a\u{1B}[1;3".utf8); b.feed(Data(e)); b.feed("2mb\u{1B}"); b.feed("[0mc"); print("escape split in reads: [\(show(b.text))]")
    b = ConsoleBuffer(); for i in 1...2500 { b.feed("line \(i)\n") }; print("line cap: \(b.lines.count) lines kept, first [\(b.lines.first ?? "")], last [\(b.lines.last ?? "")]")
    for l in ["@@step clt", "@@percent runtime 42", "@@percent runtime 250", "@@done brew", "@@fail network", "@@step nothing", "@@percent runtime x", "@@fail Bad Reason", "plain text", "@@"] {
        print("machine line \(l): \(parseMachineLine(l).map { "\($0)" } ?? "ignored")")
    }
    var sp = LineSplitter(); print("split lines: \(sp.feed(Data("@@step c".utf8))) \(sp.feed(Data("lt\n@@done clt\n@@per".utf8)))")
    func pct(_ items: [Requirement], _ events: [SetupEvent]) -> Int { var s = SetupState(items: items); events.forEach { s.apply($0) }; return s.overallPercent }
    let all = Requirement.allCases
    print("weights: " + all.map { "\($0.rawValue)=\(SetupState.weights[$0] ?? 0)" }.joined(separator: " "))
    print("all four, nothing yet: \(pct(all, []))")
    print("all four, Apple tools done: \(pct(all, [.step(.clt), .done(.clt)]))")
    print("all four, Apple and Homebrew done: \(pct(all, [.done(.clt), .done(.brew)]))")
    print("all four, engine 50 % but not its turn: \(pct(all, [.done(.clt), .step(.brew), .percent(.runtime, 50)]))")
    print("all four, at the engine step, 50 %: \(pct(all, [.done(.clt), .done(.brew), .done(.firefoxpwa), .step(.runtime), .percent(.runtime, 50)]))")
    print("all four, everything done: \(pct(all, all.map { .done($0) }))")
    for p in [0, 25, 50, 100] { print("only the engine, \(p) %: \(pct([.runtime], [.step(.runtime), .percent(.runtime, p)]))") }
    print("only Homebrew and Firefox PWA, Homebrew done: \(pct([.brew, .firefoxpwa], [.done(.brew)]))")
    print("engine step at its start (no percent yet): \(pct([.firefoxpwa, .runtime], [.done(.firefoxpwa), .step(.runtime)]))")
    for (item, p, apple) in [(nil, nil, false), (.clt, nil, false), (.clt, nil, true), (.brew, nil, false), (.firefoxpwa, nil, false), (.runtime, nil, false), (.runtime, 42, false), (.runtime, 100, false)] as [(Requirement?, Int?, Bool)] {
        print("status \(item?.rawValue ?? "none") \(p.map { "\($0) %" } ?? "-")\(apple ? " apple window" : ""): \(Strings.installStatus(item: item, percent: p, appleWindow: apple))")
    }
    exit(0)
}
if CommandLine.arguments.contains("--first-run-text") {   // every visible string of the Welcome window, per stage, with word counts
    let m = Requirements.missing()
    print("requirements missing: " + (m.isEmpty ? "none" : m.map { $0.rawValue }.joined(separator: ",")))
    if !m.isEmpty { print("free space: " + (FreeSpace.isLow() ? "low" : "ok") + " (the window starts at " + (FreeSpace.isLow() ? "lowSpace" : "install") + ")") }
    var over = false
    _ = NSApplication.shared
    print(FirstRunWindow().stackOrder())
    for stage in WelcomeStage.allCases {
        let installStages: [WelcomeStage] = [.install, .installFailed, .lowSpace, .installing, .waiting]
        if stage != .moveFirst, m.isEmpty == installStages.contains(stage) { continue }    // with requirements missing only the install stages occur, otherwise only the others
        let l = Strings.look(stage, missing: m)
        print("-- \(stage.rawValue)")
        print("   title: \(l.title ?? Strings.welcomeTitle)")
        if let x = l.line { print("   line: \(x)") }
        if let x = l.button { print("   button: \(x)" + (l.buttonEnabled ? "" : " (disabled)")) }
        if let x = l.note { print("   note: \(x)" + (l.busy ? " (spinner)" : "")) }
        if let x = l.why { print("   why: \(x)") }
        for t in l.tiles { print("   tile: \(t.name) | \(l.tileCaptions ? t.caption : "(no caption)") | icon \(t.symbol)") }
        if let x = l.smallPrint { print("   small print: \(x)") }
        let budget = Strings.budget(stage)
        if l.visibleWords > budget { over = true }
        if stage == .installFailed {
            for r in Strings.failureReasons { print("   reason \(r): \(Strings.failureLine(r))" + (Strings.failureHasNote(r) ? " + note" : "")) }
            // the budget holds for every real failure line, on both Mac kinds (the Intel explanation is a different sentence)
            // the setup runs Apple's tools, Homebrew, Firefox PWA, the engine in that order and stops at a failure: a pwa or engine failure means
            // Apple's tools and Homebrew are in, so it never shows together with the password explanation
            let reachable = Strings.failureReasons.filter { !(Strings.needsPassword(m) && ["pwa", "runtime"].contains($0)) }
            let most = [false, true].flatMap { intel in reachable.map { r -> Int in
                var l = Strings.look(.installFailed, missing: m, failure: r); l.why = Strings.passwordWhy(m, intel: intel); return l.visibleWords } }.max() ?? 0
            if most > budget { over = true }
            print("   visible words, the most with any failure reason (Apple silicon or Intel): \(most) (BUDGET installFailed ≤ \(budget))" + (most > budget ? "  OVER BUDGET" : ""))
        }
        if stage == .signIn { print("   line when returning: \(Strings.look(.signIn, missing: [], returning: true).line ?? "")") }
        if stage == .preparing {   // the note while Sign In waits: which part runs, or that it is done again after a failure
            for n in [Strings.preparingStep(1, of: CalendarPrep.parts), Strings.preparingStep(CalendarPrep.parts, of: CalendarPrep.parts), Strings.preparingAgain] {
                let v = Strings.look(.preparing, missing: [], prepNote: n)
                if v.visibleWords > budget { over = true }
                print("   note: \(n)")
                print("   visible words with that note: \(v.visibleWords)" + (v.visibleWords > budget ? "  OVER BUDGET" : ""))
            }
        }
        print("   visible words: \(l.visibleWords) (BUDGET \(stage.rawValue) ≤ \(budget))" + (l.visibleWords > budget ? "  OVER BUDGET" : ""))
    }
    exit(over ? 1 : 0)
}
if CommandLine.arguments.contains("--clipping"), CommandLine.arguments.contains("reminders") {   // only the Reminders section of Settings & More
    _ = NSApplication.shared
    let lines = ReminderSettingsPane.clippingReport()
    lines.forEach { print($0) }
    exit(lines.contains { $0.hasSuffix("CLIPPED") } ? 1 : 0)
}
if CommandLine.arguments.contains("--clipping") {   // Welcome (every stage) and Settings: any text that needs more height than its box has
    _ = NSApplication.shared
    let m = Requirements.missing()
    let installStages: [WelcomeStage] = [.install, .installFailed, .lowSpace, .installing, .waiting]
    let stages = WelcomeStage.allCases.filter { $0 == .moveFirst || m.isEmpty != installStages.contains($0) }
    let lines = FirstRunWindow().clippingReport(stages: stages) + (m.isEmpty ? SettingsWindow.shared.clippingReport() : [])
    lines.forEach { print($0) }
    exit(lines.contains { $0.hasSuffix("CLIPPED") } ? 1 : 0)
}
if CommandLine.arguments.contains("--welcome-frames") {   // the install stage laid out: where the button sits and how it looks
    _ = NSApplication.shared
    FirstRunWindow().framesReport().forEach { print($0) }
    exit(0)
}
if CommandLine.arguments.contains("--status-lines") {   // every status sentence of the menu with its length (limit: fits the menu)
    var long = false
    for t in Plain.all { print("\(String(format: "%2d", t.count))  \(t)" + (t.count > Plain.maxLength ? "  TOO LONG" : "")); if t.count > Plain.maxLength { long = true } }
    exit(long ? 1 : 0)
}
if CommandLine.arguments.contains("--settings-text"), CommandLine.arguments.contains("reminders") {   // the Reminders section has its own budget (45 words); the page keeps its 70
    _ = NSApplication.shared
    let r = ReminderSettingsPane.textReport()
    r.lines.forEach { print($0) }
    exit(r.over ? 1 : 0)
}
if CommandLine.arguments.contains("--settings-text") {   // every visible string of the Settings & More page, with the word count
    let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] == nil ? "dev build" : versionLine()
    let shown = SettingsText.visibleStrings(version: version)
    let results = SettingsText.resultStrings()
    var bad = false
    print("header and text:"); for t in shown { print("  " + t) }
    print("toggles (not counted): \(SettingsText.openAtLoginToggle): \(LoginItem.isEnabled ? "on" : "off"); \(SettingsText.liveToggle): \(LiveSetting.isOn ? "on" : "off"); \(UpdateText.toggle): on by default in a release (Info.plist)")
    print("buttons (not counted): \(SettingsText.setupButton) | \(UpdateText.button) | \(SettingsText.buttons.joined(separator: " | "))")
    print("result line, one at a time:"); for t in results { print("  " + t) }
    let words = shown.reduce(0) { $0 + wordCount($1) }
    let worst = words + (results.map { wordCount($0) }.max() ?? 0)
    print("visible words: \(words) at rest, \(worst) with the longest result line (limit \(SettingsText.budget))" + (worst > SettingsText.budget ? "  OVER BUDGET" : ""))
    let everything = shown + results + [SettingsText.liveToggle, SettingsText.openAtLoginToggle, SettingsText.setupButton, UpdateText.toggle, UpdateText.button] + SettingsText.buttons
    for t in everything where t.contains("/") || t.contains("\\") { print("PATH IN TEXT: \(t)"); bad = true }
    // Calendars and Accounts (only when accounts are known): its own budget, apart from the page's (names and addresses are not counted)
    var calOver = false
    let cal = CalendarsSection.textLines()
    if !cal.isEmpty {
        print("calendars and accounts:"); for t in cal { print("  " + t) }
        let w = CalendarsText.visibleStrings().reduce(0) { $0 + wordCount($1) }
        calOver = w > CalendarsText.budget
        print("visible words in Calendars and Accounts: \(w) (limit \(CalendarsText.budget), calendar names and addresses not counted)" + (calOver ? "  OVER BUDGET" : ""))
    }
    exit(worst > SettingsText.budget || bad || calOver ? 1 : 0)
}
if let i = CommandLine.arguments.firstIndex(of: "--reminder-preview"), i + 1 < CommandLine.arguments.count {   // design pictures of the reminders and accounts (early look), then exit
    ReminderPreview.run(CommandLine.arguments[i + 1]); exit(0)
}
if CommandLine.arguments.contains("--reminder-plan") { exit(ReminderPlanMode.run(arguments: CommandLine.arguments)) }   // the reminder rules as text (tests), no window
if CommandLine.arguments.contains("--notice-corner-check") { let r = NoticeController.cornerCheckReport(); r.lines.forEach { print($0) }; exit(r.failed ? 1 : 0) }   // the notice window is clear outside its rounded corners
if CommandLine.arguments.contains("--reminder-screens") { _ = NSApplication.shared; ReminderPlanMode.screenTable().forEach { print($0) }; exit(0) }   // which screen the notice goes to, on made-up screens
if CommandLine.arguments.contains("--join-keycap-lines") {   // the shortcut's key cap on the notice's first Join stays on one line, also for long combinations: the notice is no taller than with no key
    let row = ReminderRow(key: "k", title: "Design review", timeText: "10:00 – 10:30", calendar: "", account: "", colorHex: nil, service: "Google Meet", pill: "in 2 min", urgent: false)
    func height(_ key: String?) -> Int { Int(NSHostingView(rootView: ReminderNotice(rows: [row], shortcut: ShortcutHint(held: key, taken: nil))).fittingSize.height) }
    let plain = height(nil)
    for k in ["⌃⇧J", "⌃⌥⌘K", "⌃⌥⇧⌘K"] { let h = height(k); print("\(k): notice " + (h == plain ? "as tall as with no key" : "TALLER than with no key (\(plain) -> \(h) pt): the key cap wraps")) }
    exit(0)
}
if CommandLine.arguments.contains("--join-shortcut-stored") {   // what a value of reminders.json becomes (missing, damaged, too weak: the default)
    let cases: [Any?] = [nil, "off", "OFF", "ctrl+shift+j", "alt+meta+k", "shift+j", "j", "ctrl+j", "ctrl+shift+", "ctrl+shift+jj", "ctrl+shift+é", 42]
    for c in cases { print("\(c.map { "\($0)" } ?? "missing") -> \(JoinShortcut.fromStored(c).map { $0.stored } ?? "off")") }
    exit(0)
}
if CommandLine.arguments.contains("--join-shortcut-table") { ReminderPlanMode.joinShortcutTable().forEach { print($0) }; exit(0) }   // parse, labels, check and lease of the join shortcut
if CommandLine.arguments.contains("--reminder-keys") { ReminderPlanMode.keyTable().forEach { print($0) }; exit(0) }   // the key table of the full-screen card
if CommandLine.arguments.contains("--dock-hook-script") { print(DockIcon.script); exit(0) }
// CalendarDesk --offline-rules-test: the pure rules behind the offline menu (retry schedule, one read at a time, network error codes, seeding), then exit
if CommandLine.arguments.contains("--offline-rules-test") { OfflineRules.table().forEach { print($0) }; exit(0) }
if CommandLine.arguments.contains("--offline-page-test") { OfflinePage.selfTest().forEach { print($0) }; exit(0) }
if CommandLine.arguments.contains("--offline-page-html") { print(OfflinePage.pageText()); exit(0) }
if CommandLine.arguments.contains("--offline-page-module") { print(OfflinePage.module); exit(0) }
if CommandLine.arguments.contains("--dock-hook-test") { DockIcon.selfTest().forEach { print($0) }; exit(0) }
if CommandLine.arguments.contains("--menu-target-test") { DockIcon.menuTargetSelfTest().forEach { print($0) }; exit(0) }   // the "Check for Updates…" item: a click lands in a plain array, no js-ctypes callback
if CommandLine.arguments.contains("--date-icon-check") { DateIcon.dateIconCheck(); exit(0) }
if let i = CommandLine.arguments.firstIndex(of: "--date-icon-png"), i + 1 < CommandLine.arguments.count {   // draw the date icon (light and dark, 1024 and 64 px) into a folder, to look at
    let dir = URL(fileURLWithPath: CommandLine.arguments[i + 1])
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    var c = DateComponents(); c.year = 2026; c.month = 12; c.day = 2; c.hour = 12
    let date = Calendar(identifier: .gregorian).date(from: c) ?? Date()
    for dark in [false, true] { for size in [1024, 64] {
        let rep = DateIcon.render(date: date, size: size, dark: dark)
        try? DateIcon.png(of: rep, size: size)?.write(to: dir.appendingPathComponent("date-\(dark ? "dark" : "light")-\(size).png"))
    } }
    exit(0)
}
if CommandLine.arguments.contains("--update-icon") {
    do { print(try DateIcon.updateCalendarAppIcon()); exit(0) } catch { print("error: \(error.localizedDescription)"); exit(1) }
}
if let i = CommandLine.arguments.firstIndex(of: "--prepare-profile"), i + 3 < CommandLine.arguments.count {   // step 4 alone, on a throwaway web app
    let a = CommandLine.arguments
    do { try CalendarSetup.prepareProfile(pwa: a[i + 1], siteID: a[i + 2], profile: URL(fileURLWithPath: a[i + 3])); print("prepared") }
    catch { print("failed"); exit(1) }
    exit(0)
}
if CommandLine.arguments.contains("--setup-calendar-app") {
    let setup = CalendarSetup(dryRun: CommandLine.arguments.contains("--dry-run")) { print($0) }
    if !CommandLine.arguments.contains("--dry-run") { SetupLog.start() }
    do { try setup.run(); if !CommandLine.arguments.contains("--dry-run") { SetupLog.finished() }; exit(0) }
    catch SetupFailure.needsFirefoxPWA {
        print("firefoxpwa is missing. Open the Welcome window (Settings & More > Set Up Calendar Desk…) and click \"Install in Terminal\"."); exit(1)
    } catch { print("error: \(error.localizedDescription)"); exit(1) }
}
if CommandLine.arguments.contains("--click-all") {
    // Clicks every row, Join button, link and footer item of the menu (through the real handlers) and prints what each would open.
    let log = FileManager.default.temporaryDirectory.appendingPathComponent("manly-calendar-clicks-\(getpid()).log")
    setenv("NEXTCAL_OPEN_LOG", log.path, 1)
    if ProcessInfo.processInfo.environment["NEXTCAL_HOME"] != nil { Config.removeLegacyCache() }
    let (from, to) = window()
    let r = loadEvents(from: from, to: to)
    if let ev = r.events { delegate.events = ev; delegate.lastUpdated = now(); delegate.source = r.source }
    delegate.lastError = r.problem
    delegate.rebuild()
    func opened(_ what: () -> Void) -> String {
        try? FileManager.default.removeItem(at: log); what()
        let t = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        let lines = t.split(separator: "\n").map(String.init)
        return lines.isEmpty ? "(nothing opens)" : lines.joined(separator: " ; ")
    }
    for m in delegate.menu.items where !m.isSeparatorItem && m.action != nil {
        if let row = m.view as? EventRowView {
            print("row  \(m.title) -> " + opened { row.clickRow() })
            if (m.representedObject as? EventLinks)?.join != nil { print("join \(m.title) -> " + opened { row.clickJoin() }) }
        } else if m.action == #selector(AppDelegate.openLink(_:)) { print("link \(m.title) -> " + opened { delegate.openLink(m) })
        } else if m.action == #selector(AppDelegate.openEvent(_:)) { print("more \(m.title) -> " + opened { delegate.openEvent(m) })
        } else if m.action == #selector(AppDelegate.joinEvent(_:)) { print("menu \(m.title) -> " + opened { delegate.joinEvent(m) })
        } else if m.action == #selector(AppDelegate.openCalendar) { print("menu \(m.title) -> " + opened { delegate.openCalendar() }) }
    }
    try? FileManager.default.removeItem(at: log)
    exit(0)
}
// CalendarDesk --accounts-discover: account discovery on fake answers (NEXTCAL_FAKE_ACCOUNTS="200:a@example.com,200:b@example.org,401"), no network
if CommandLine.arguments.contains("--accounts-discover") {
    let answers = fakeAccountAnswers(ProcessInfo.processInfo.environment["NEXTCAL_FAKE_ACCOUNTS"] ?? "")
    let d = discoverAccounts { i in i < answers.count ? answers[i] : AccountAnswer(status: 401, address: nil) }
    for a in d.accounts { print("account \(a.index): \(a.address.isEmpty ? "(no address)" : a.address)") }
    print("accounts: \(d.accounts.count); \(d.reason)")
    exit(0)
}
// CalendarDesk --add-account-route: what "Add Google Account…" opens, without opening anything
if CommandLine.arguments.contains("--add-account-route") {
    let log = FileManager.default.temporaryDirectory.appendingPathComponent("manly-calendar-add-account-\(getpid()).log")
    try? FileManager.default.removeItem(at: log)
    setenv("NEXTCAL_OPEN_LOG", log.path, 1)
    CalendarsSection.addAccount()
    print("Add Google Account… -> " + ((try? String(contentsOf: log, encoding: .utf8)) ?? "(nothing opens)").trimmingCharacters(in: .whitespacesAndNewlines))
    print("route: \(linkRoute(CalendarsText.addAccountURL).rawValue)")
    try? FileManager.default.removeItem(at: log)
    exit(0)
}
// CalendarDesk --calendar-choices: the accounts and calendars the app knows, each tick, and the accounts whose ticks are only kept
if CommandLine.arguments.contains("--calendar-choices") {
    let (from, to) = window()
    _ = loadEvents(from: from, to: to)   // registers the accounts, as a read does
    let accounts = CalendarRegistry.shared.accounts
    for a in accounts {
        print("account \(a.address): signed in")
        for c in a.calendars { print("  [\(CalendarChoices.shared.isTicked(a.address, c.id) ? "x" : " ")] \(c.name) (\(c.id)) \(c.color ?? "-")") }
    }
    for k in CalendarChoices.shared.keptAccounts(excluding: accounts.map { $0.address }, at: now()) { print("account \(k.address): signed out, ticks kept, \(k.daysLeft) days left") }
    exit(0)
}
// CalendarDesk --calendars-sim "untick Name; tick Name": plays ticks on the loaded data; prints the menu rows after each step and whether a read was asked
if let i = CommandLine.arguments.firstIndex(of: "--calendars-sim"), i + 1 < CommandLine.arguments.count {
    let (from, to) = window()
    let r = loadEvents(from: from, to: to)
    delegate.events = r.events ?? []; delegate.loadedRaw = r.raw ?? delegate.events; delegate.lastUpdated = now(); delegate.source = r.source
    delegate.setUpOverride = false; delegate.simulating = true
    func rows(_ label: String) {
        delegate.rebuild()
        print("== \(label)  (reads asked: \(delegate.readRequests))")
        for m in delegate.menu.items where m.view is EventRowView { print("  " + m.title) }
    }
    rows("start")
    for step in CommandLine.arguments[i + 1].split(separator: ";").map({ $0.trimmingCharacters(in: .whitespaces) }) {
        let parts = step.split(separator: " ", maxSplits: 1).map(String.init)
        guard parts.count == 2, ["tick", "untick"].contains(parts[0]) else { print("?? \(step)"); continue }
        var done = false
        for a in CalendarRegistry.shared.accounts { for c in a.calendars where c.name == parts[1] {
            CalendarChoices.shared.setTicked(a.address, c.id, parts[0] == "tick"); done = true
        } }
        guard done else { print("?? no calendar named \(parts[1])"); continue }
        delegate.calendarTicked(parts[0] == "tick")
        rows(step)
    }
    exit(0)
}
// CalendarDesk --offline-sim "start; feed dead; wait 40; refresh; feed <file>"
// The menu's own loop without a window or a real clock: `start` shows the saved list and reads once; `refresh` is Refresh Now (the
// one-minute gate applies); `wait N` moves the clock N seconds and fires the timers as the app does (a read every 300 s, and every 30 s
// while offline: 30 s after the first offline read, then every 60 s); `feed dead` makes the private address unreachable (connection refused), `feed <file>` is the network being back.
// After each step: the bar title, the meetings, the status rows, and whether the saved file exists.
if let i = CommandLine.arguments.firstIndex(of: "--offline-sim"), i + 1 < CommandLine.arguments.count {
    let clock = DateFormatter(); clock.dateFormat = "HH:mm:ss"; clock.timeZone = TimeZone(identifier: "UTC")
    var elapsed = 0
    func stamp() -> String { "+" + clock.string(from: Date(timeIntervalSince1970: Double(elapsed))) }
    delegate.setUpOverride = false
    delegate.keepsFile = ProcessInfo.processInfo.environment["NEXTCAL_HOME"] != nil
    func read(_ trigger: RefreshGate.Trigger, _ label: String) {
        guard delegate.gate.allow(trigger, at: now()) else { if trigger == .manual { delegate.refusedRefresh = true }; print("\(stamp()) \(label): turned away, the last read is less than a minute old"); return }
        let (from, to) = window()
        let r = loadEvents(from: from, to: to)
        delegate.finishRead(r)
        delegate.gate.finished(trigger, offline: r.offline, at: now())
        print("\(stamp()) \(label): " + (r.events != nil ? "read \(r.events!.count) meetings" : r.signedOut ? "signed out" : r.offline ? "no network" : "failed: \(r.problem ?? "?")"))
    }
    func show() {
        delegate.updateTitle(); delegate.rebuild()
        print("   bar: \(delegate.item.button?.title.trimmingCharacters(in: .whitespaces) ?? "")")
        print("   meetings: \(delegate.menu.items.filter { $0.view is EventRowView }.count)")
        for m in delegate.menu.items where m.title.hasPrefix("Offline") || m.title.hasPrefix("Updated") || m.title.hasPrefix("Up to date") || m.title.hasPrefix("⚠︎") || m.title == Plain.signInItem { print("   row: \(m.title)") }
        print("   saved file: \(FileManager.default.fileExists(atPath: SavedMeetings.file.path) ? "yes" : "no")")
    }
    for step in CommandLine.arguments[i + 1].split(separator: ";").map({ $0.trimmingCharacters(in: .whitespaces) }) {
        let parts = step.split(separator: " ", maxSplits: 1).map(String.init)
        switch parts[0] {
        case "start": delegate.restoreSaved(); read(.start, "start")
        case "refresh": read(.manual, "Refresh Now")
        case "feed": setenv("NEXTCAL_ICS_FILE", parts.count > 1 && parts[1] != "dead" ? parts[1] : "http://127.0.0.1:9/feed.ics", 1); print("\(stamp()) feed: \(parts.count > 1 && parts[1] != "dead" ? "back" : "unreachable")")
        case "wait":
            for _ in 0..<(Int(parts.count > 1 ? parts[1] : "") ?? 0) {
                elapsed += 1; simClockOffset = Double(elapsed)
                if elapsed % Int(RefreshGate.timerInterval) == 0 { read(.timer, "timer") }
                else if delegate.data.retryDue(at: now()) { read(.offlineRetry, "offline retry") }
            }
        default: print("?? \(step)"); continue
        }
        show()
    }
    exit(0)
}

if CommandLine.arguments.contains("--menu") {
    // the test mode only cleans a scratch folder, never the real settings folder
    if ProcessInfo.processInfo.environment["NEXTCAL_HOME"] != nil { Config.removeLegacyCache() }
    let (from, to) = window()
    delegate.keepsFile = ProcessInfo.processInfo.environment["NEXTCAL_HOME"] != nil   // like the cleaning above: a scratch folder only
    delegate.restoreSaved()   // a "restart" is a second process with the same NEXTCAL_HOME: the last good list comes first, then the read
    let r = loadEvents(from: from, to: to)
    delegate.finishRead(r)    // MenuData decides; a good read saves the list, a sign-out deletes it
    delegate.setUpOverride = ProcessInfo.processInfo.environment["NEXTCAL_FAKE_SETUP"] == "pending"   // tests: never the real first-run flag
    delegate.updateTitle()
    delegate.rebuild()
    print("TITLE:\(delegate.item.button?.title ?? "")")
    print("ICON:\(delegate.look.symbol)")
    if let tip = delegate.look.tooltip { print("TOOLTIP:\(tip)") }
    for m in delegate.menu.items {
        if m.isSeparatorItem { print("  ------"); continue }
        if m.isAlternate { print("  ALT: \(m.title)   [⌥]"); continue }   // shown instead of the row above while ⌥ is held
        let key = m.keyEquivalent.isEmpty ? "" : "   [⌘\(m.keyEquivalent)]"
        let join = (m.representedObject as? EventLinks)?.join != nil && m.view != nil ? "   [Join button]" : ""
        print("  " + String(repeating: "  ", count: m.indentationLevel / 2) + m.title + key + join)
    }
    print("SPOKEN:\(delegate.look.spoken)")   // the VoiceOver label of the menu bar item
    if ProcessInfo.processInfo.environment["NEXTCAL_MENU_FIT"] != nil {   // tests: the planned height against the screen's budget
        let r = MenuFit.rows
        print(String(format: "FIT: planned %.0f pt, budget %.0f pt, rows %.0f,%.0f,%.0f,%.0f margin %.0f", delegate.plannedHeight, delegate.menuHeightBudget(), r.item, r.event, r.header, r.separator, r.margin))
    }
    exit(0)
}
Config.prepareForLaunch()      // one-time copy from the early build: only here, never in the command-line modes
Config.removeLegacyCache()   // silent, cheap: an older version kept a copy of the calendar here
app.run()
