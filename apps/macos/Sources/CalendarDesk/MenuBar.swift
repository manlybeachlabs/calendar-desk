import Cocoa
import Network

func short(_ s: String, _ n: Int = 24) -> String { s.count > n ? String(s.prefix(n - 1)) + "…" : s }
func duration(_ minutes: Int) -> String { minutes < 60 ? "\(minutes)m" : "\(minutes / 60)h" + (minutes % 60 == 0 ? "" : " \(minutes % 60)m") }

/// Idle icon: a beach umbrella from 05:00 until 19:00, a moon with stars otherwise. Pure, so the tests can fake the clock.
func idleSymbol(at date: Date) -> String {
    let hour = Calendar.current.component(.hour, from: date)
    return (5..<19).contains(hour) ? "beach.umbrella.fill" : "moon.stars.fill"
}
/// Times follow the Mac's 12 or 24 hour setting. NEXTCAL_LOCALE fixes the locale (tests).
let menuLocale: Locale = ProcessInfo.processInfo.environment["NEXTCAL_LOCALE"].map { Locale(identifier: $0) } ?? Locale.current
func makeTimeFormatter() -> DateFormatter { let f = DateFormatter(); f.locale = menuLocale; f.setLocalizedDateFormatFromTemplate("jmm"); return f }
/// One formatter for the whole run (the title is refreshed every 20 seconds).
let barTimeFormatter: DateFormatter = makeTimeFormatter()
func menuTime(_ d: Date) -> String { barTimeFormatter.string(from: d) }
let idleTooltip = "No more meetings today"
let defaultSymbol = "calendar-desk"   // not an SF Symbol: the Calendar Desk mark, drawn by `brandBarImage`
/// The menu bar picture for a symbol name: the brand mark for `defaultSymbol`, an SF Symbol (the idle umbrella and moon) otherwise. Always a template image.
func barImage(_ name: String, description: String?) -> NSImage? {
    let img = name == defaultSymbol ? brandBarImage(description: description) : NSImage(systemSymbolName: name, accessibilityDescription: description)
    img?.isTemplate = true
    return img
}
/// Outline of the Calendar Desk logo (a calendar with a lightning bolt), 18 pt, one colour: macOS tints it for light, dark and tinted menu bars.
func brandBarImage(description: String?) -> NSImage {
    let img = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
        NSColor.black.setStroke(); NSColor.black.setFill()
        let body = NSBezierPath(roundedRect: NSRect(x: 2.5, y: 1.5, width: 13, height: 12.5), xRadius: 3, yRadius: 3)
        body.lineWidth = 1.3; body.stroke()
        let band = NSBezierPath(); band.move(to: NSPoint(x: 2.5, y: 10.6)); band.line(to: NSPoint(x: 15.5, y: 10.6)); band.lineWidth = 1.3; band.stroke()
        for x in [6.0, 12.0] {   // the two rings
            let ring = NSBezierPath(); ring.move(to: NSPoint(x: x, y: 12.6)); ring.line(to: NSPoint(x: x, y: 16.4))
            ring.lineWidth = 1.4; ring.lineCapStyle = .round; ring.stroke()
        }
        let bolt = NSBezierPath()   // the lightning bolt, filled
        bolt.move(to: NSPoint(x: 10.1, y: 9.3)); bolt.line(to: NSPoint(x: 6.7, y: 5.5)); bolt.line(to: NSPoint(x: 8.7, y: 5.5))
        bolt.line(to: NSPoint(x: 7.9, y: 2.8)); bolt.line(to: NSPoint(x: 11.3, y: 6.7)); bolt.line(to: NSPoint(x: 9.3, y: 6.7)); bolt.close()
        bolt.fill()
        return true
    }
    img.isTemplate = true
    img.accessibilityDescription = description
    return img
}
let barMaxWidth: CGFloat = 140
let isolateStart = "\u{2068}", isolateEnd = "\u{2069}"   // keeps a right-to-left title from reordering the numbers around it

/// What the menu bar item shows: some text next to the calendar symbol, or, with no meeting left today, no text and the idle symbol.
struct BarLook: Equatable {
    var text: String        // empty = icon only
    var symbol: String
    var tooltip: String?
    var spoken: String = "Calendar Desk"   // the VoiceOver label of the item
}

/// `prefix + title + suffix`, cut by width (not by characters) to `barMaxWidth` in the menu bar font; the title gives way, with "…".
func fitBarText(prefix: String, title: String, suffix: String) -> String {
    let font = NSFont.menuBarFont(ofSize: 0)
    func width(_ t: String) -> CGFloat { (t as NSString).size(withAttributes: [.font: font]).width }
    let chars = Array(title)
    for n in stride(from: chars.count, through: 0, by: -1) {
        let text = prefix + isolateStart + String(chars[0..<n]) + (n < chars.count ? "…" : "") + isolateEnd + suffix
        if width(text) <= barMaxWidth || n == 0 { return text }
    }
    return prefix + suffix
}
func minutesWord(_ m: Int) -> String { m == 1 ? "1 minute" : "\(m) minutes" }

/// `loaded`: events were fetched at least once. `failed`: the last fetch failed. `current`/`next`: the running meeting, the next one today.
/// `setUp`: the Welcome window's set-up is not finished yet; the bar says "Set up" instead of "Not connected".
func barLook(loaded: Bool, failed: Bool, current: Event?, next: Event?, at t: Date, setUp: Bool = false) -> BarLook {
    if !loaded && setUp {
        return BarLook(text: "Set up", symbol: defaultSymbol, tooltip: nil, spoken: "Calendar Desk. Set up needed")
    }
    if !loaded {
        return BarLook(text: failed ? "Not connected" : "Loading…", symbol: defaultSymbol, tooltip: nil, spoken: "Calendar Desk. " + (failed ? "Not connected" : "Loading"))
    }
    if let c = current {
        let m = max(1, Int(ceil(c.end.timeIntervalSince(t) / 60)))
        return BarLook(text: fitBarText(prefix: "▸ ", title: c.title, suffix: " · \(duration(m)) left"), symbol: defaultSymbol, tooltip: nil,   // ▸ = running
                       spoken: "Calendar Desk. Now: \(c.title), \(minutesWord(m)) left")
    }
    if let n = next {
        let m = Int(ceil(n.start.timeIntervalSince(t) / 60))
        let soon = m <= 60
        let when = menuTime(n.start)
        return BarLook(text: fitBarText(prefix: "", title: n.title, suffix: soon ? " in \(m)m" : " at \(when)"), symbol: defaultSymbol, tooltip: nil,
                       spoken: "Calendar Desk. Next: \(n.title), " + (soon ? "in \(minutesWord(m))" : "at \(when)"))
    }
    return BarLook(text: "", symbol: idleSymbol(at: t), tooltip: idleTooltip, spoken: "Calendar Desk. No more meetings today")   // nothing left today: no text, just the fun icon
}

/// The menu bar item: loads events, keeps the title fresh and builds the menu.
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let menu = NSMenu()
    /// What the menu shows and why (SavedMeetings.swift's pure piece: the test modes use it too). `events`: ticked calendars, each meeting once,
    /// declined ones gone. `loadedRaw`: what the last read (or the saved file) brought, so a tick change filters it again at once.
    var data = MenuData()
    var events: [Event] { get { data.events } set { data.events = newValue } }
    var loadedRaw: [Event] { get { data.loadedRaw } set { data.loadedRaw = newValue } }
    var lastUpdated: Date? { get { data.lastUpdated } set { data.lastUpdated = newValue } }
    var lastError: String? { get { data.lastError } set { data.lastError = newValue } }
    var pathMonitor: NWPathMonitor?
    var keepsFile = true   // false in the command-line modes that run without NEXTCAL_HOME: they never touch the real settings folder
    var lastLiveRead: Date?   // the last time a live read worked (the Welcome window asks, after "Sign In Again…")
    var source: String? { get { data.source } set { data.source = newValue } }
    /// Nil: follows the real state (the first-run flag). Tests (`--menu`): NEXTCAL_FAKE_SETUP=pending|done.
    var setUpOverride: Bool?
    var setUpPending: Bool { setUpOverride ?? !FirstRun.isDone }
    var refusedRefresh = false   // the last "Refresh Now" was turned away by the one-minute gate: the data is up to date
    var menuOpen = false
    let timeFmt: DateFormatter = makeTimeFormatter()
    let dayFmt: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en"); f.setLocalizedDateFormatFromTemplate("EEEdMMM"); return f }()   // day names stay English
    let rangeFmt: DateIntervalFormatter = { let f = DateIntervalFormatter(); f.locale = menuLocale; f.timeStyle = .short; f.dateStyle = .none; return f }()

    func applicationWillTerminate(_ n: Notification) { CrashMarker.cleanQuit(); gateCleanup(); EngineUpdater.stopDownload() }   // a download never goes on alone
    /// While Calendar Desk restarts the Calendar window on the engine, the old window's quit hook asks Calendar Desk to quit too: refused then.
    /// Only a plain quit sent by another program (the hook's `--quit` copy) is refused: a logout, restart or shutdown carries a quit
    /// reason, and a quit from inside (Sparkle's install and relaunch, Quit Calendar Desk) is no Apple event.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard EngineRestart.inProgress, !quitting, let ev = NSAppleEventManager.shared().currentAppleEvent,
              ev.eventClass == kCoreEventClass, ev.eventID == kAEQuitApplication,
              ev.attributeDescriptor(forKeyword: kAEQuitReason) == nil else { return .terminateNow }
        Engine.log("a quit request during the Calendar window's restart (its quit hook) was refused")
        return .terminateCancel
    }   // the page hashes do not stay on disk after quit

    /// Set while this program is quitting or has just started the window app hidden (a "reopen" must not bring a window forward then).
    var quitting = false
    var hiddenStartUntil: Date?

    /// Posted to the copy that is already running when a second copy is started with --show-settings (see below).
    static let showSettingsName = Notification.Name(Requirements.bundleID + ".show-settings")

    /// Posted to the running copy when a second copy is started with --check-for-updates ("Check for Updates…" in the Calendar app's menu).
    static var termSource: DispatchSourceSignal?
    static let checkForUpdatesName = Notification.Name(Requirements.bundleID + ".check-for-updates")

    func applicationDidFinishLaunching(_ n: Notification) {
        // One copy only: a second one (another copy of the app, or a start from the Calendar app's menu) hands over and quits.
        // The exception: a copy that runs from the disk image can only say "drag me first", so the one from Applications takes over from it.
        if let id = Bundle.main.bundleIdentifier {
            let others = NSRunningApplication.runningApplications(withBundleIdentifier: id).filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
            if !others.isEmpty {
                let fromImage = others.allSatisfy { app in
                    guard let url = app.bundleURL else { return false }
                    let ro = (try? url.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly) == true
                    return runsFromDiskImage(path: url.path, volumeReadOnly: ro)
                }
                if launchHandover(otherFromDiskImage: fromImage, selfFromDiskImage: Requirements.runsFromDiskImageNow()) == .takeOver {
                    others.forEach { $0.terminate() }
                    for _ in 0..<30 where others.contains(where: { !$0.isTerminated }) { Thread.sleep(forTimeInterval: 0.1) }
                    others.filter { !$0.isTerminated }.forEach { $0.forceTerminate() }
                    CrashMarker.cleanQuit()   // the copy that was taken over cannot clean up after itself: this was no crash
                } else {
                    if CommandLine.arguments.contains("--show-settings") {
                        DistributedNotificationCenter.default().postNotificationName(AppDelegate.showSettingsName, object: nil, userInfo: nil, deliverImmediately: true)
                    }
                    if CommandLine.arguments.contains("--check-for-updates") {
                        DistributedNotificationCenter.default().postNotificationName(AppDelegate.checkForUpdatesName, object: nil, userInfo: nil, deliverImmediately: true)
                    }
                    exit(0)
                }
            }
        }
        ProblemReport.mainLoopRuns = true
        ProblemReport.knownTitles = { [weak self] in (self?.data.loadedRaw ?? []).map(\.title) + (self?.data.events ?? []).map(\.title) }   // meeting titles are hidden in a report
        // After a crash (docs/spec-report-form.md, section 5): the marker of the last run was still there. The GUI only: the test modes never get here.
        CrashMarker.foundAtStart = CrashMarker.start()
        // a SIGTERM (a shutdown, an installer, `kill`) is a normal quit: it goes through applicationWillTerminate, which removes the marker
        signal(SIGTERM, SIG_IGN)
        let term = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        term.setEventHandler { NSApp.terminate(nil) }
        term.resume(); AppDelegate.termSource = term
        if CrashMarker.foundAtStart { DispatchQueue.main.asyncAfter(deadline: .now() + ReportFlow.crashPromptDelay) { ReportFlow.crashPrompt() } }
        ReportFlow.openFromEnvironment()   // developer only (evidence pictures): NEXTCAL_OPEN_REPORT
        DistributedNotificationCenter.default().addObserver(forName: AppDelegate.showSettingsName, object: nil, queue: .main) { _ in SettingsWindow.show() }
        DistributedNotificationCenter.default().addObserver(forName: AppDelegate.checkForUpdatesName, object: nil, queue: .main) { _ in AppUpdater.shared.checkForUpdates() }
        // Settings and Welcome belong to a program with no menu of its own: while one of them is key it gets the small menu (Edit,
        // ⌘Q, ⌘W), and the menu goes away when they close.
        NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { n in
            if n.object is AppWindow { NSApp.mainMenu = MinimalMenu.build() }
        }
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { n in
            if n.object is AppWindow { NSApp.mainMenu = nil }
        }
        menu.delegate = self
        useRealScreen = true
        item.menu = menu
        if let b = item.button {
            b.image = barImage(defaultSymbol, description: "Calendar Desk")
            b.imagePosition = .imageLeading
        }
        item.autosaveName = "manly-calendar"
        // after the Mac wakes: the network needs a moment, then fetch once (the gate lets .setup pass)
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { self?.poll(.setup) }
        }
        item.isVisible = true
        restoreSaved()   // the last list this Mac read, at once: the menu and the reminders work before (and without) a read
        poll(.start)
        updateTitle()
        let reminders = ReminderCenter.shared   // meeting reminders: events go in through update(events:), the bar signal comes back through updateTitle
        reminders.requestRead = { [weak self] in self?.poll(.reminder) }
        reminders.reread = { [weak self] in self?.poll(.setup) }
        reminders.refreshBar = { [weak self] in self?.updateTitle() }
        reminders.openMenu = { [weak self] in self?.item.button?.performClick(nil) }
        reminders.start()
        dateIcon.start()
        Engine.applyStarterAsync()   // the app file's starter, when the engine is ready
        EngineUpdater.start()        // an engine for people who had Calendar Desk before it (never in tests)
        if EngineUpdater.allowed { PasskeyStatus.start() }   // the passkey row and note, and the one question to restart the window
        DispatchQueue.main.async { AppUpdater.shared.start() }   // Sparkle, after the menu bar item is up (Updates.swift)
        let welcome = FirstRunWindow()
        welcome.onChanged = { [weak self] in self?.poll(.setup) }
        welcome.currentSource = { [weak self] in self?.source }
        welcome.requestRead = { [weak self] in self?.poll(.setup) }
        welcome.readWorked = { [weak self] since in (self?.lastLiveRead ?? .distantPast) > since }
        FirstRunWindow.shared = welcome
        SettingsWindow.shared.onChanged = { [weak self] in self?.poll(.setup) }
        CalendarsSection.shared.onTick = { [weak self] on in self?.calendarTicked(on) }
        CalendarsSection.shared.onListWanted = { [weak self] in self?.poll(.setup) }   // through the refresh gate and the live guard like every read
        if !FirstRun.isDone { FirstRunWindow.show() }   // until the set-up is finished (a sign-in marks it done); the menu's "Set Up Calendar Desk…" opens it again
        else if FirstRun.installRequested, !ConnectFlow.isConnected() { FirstRunWindow.show() }   // the Terminal install ended and started Calendar Desk again
        let reason = launchReason(arguments: CommandLine.arguments, launchedAsLoginItem: launchedAsLoginItem())
        if loginStartsWindowApp(reason, calendarAppSetUp: calendarAppIsSetUp()) {   // one switch starts both parts, the window hidden
            hiddenStartUntil = Date().addingTimeInterval(20)
            startCalendarAppHidden()
        }
        if reason == .showSettings { SettingsWindow.show() }   // from the Calendar app's "Settings & More…"
        // from the Calendar app's "Check for Updates…" when no copy ran: queued after AppUpdater.start() above (same queue, in order)
        if reason == .checkForUpdates { DispatchQueue.main.async { AppUpdater.shared.checkForUpdates() } }
        // Opening Calendar Desk opens the app: the Calendar window (not at login, not for the settings, not before the Welcome window has set it up).
        // set-up unfinished (not signed in yet): the Welcome window alone, in front; its Sign In opens the Calendar window
        if launchOpensCalendarWindow(reason, calendarAppSetUp: calendarAppIsSetUp()), FirstRun.isDone { openInCalendarApp(nil) }   // (a cold start renames the Calendar app first)
        else { DispatchQueue.global(qos: .utility).async { CalendarAppName.ensure() } }   // an earlier build named it after Google
        if ProcessInfo.processInfo.environment["NEXTCAL_DEBUG"] != nil {
            for t in [1.0, 4.0, 8.0] { DispatchQueue.main.asyncAfter(deadline: .now() + t) {
                let w = self.item.button?.window
                NSLog("manly-calendar debug: visible=%d windowNumber=%d windowFrame=%@ title=%@", self.item.isVisible ? 1 : 0, w?.windowNumber ?? -1, String(describing: w?.frame), self.item.button?.title ?? "nil")
            } }
        }
        Timer.scheduledTimer(withTimeInterval: RefreshGate.timerInterval, repeats: true) { [weak self] _ in self?.poll(.timer) }   // live mode is polled gently: every 5 minutes
        Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in self?.updateTitle() }
        // no network: try again after 30 seconds, then every 55 seconds (OfflineBackoff), and as soon as the Mac says a network is there (2 seconds later, it needs a moment)
        Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in if self?.data.retryDue(at: now()) == true { self?.poll(.offlineRetry) } }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            guard path.status == .satisfied else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { if self?.data.offline == true { self?.poll(.offlineRetry) } }
        }
        monitor.start(queue: DispatchQueue(label: "calendar-desk.network-path"))
        pathMonitor = monitor
    }

    /// Shows the saved list (when there is one) as if it had just been read; `lastUpdated` is when it really was.
    func restoreSaved() {
        guard keepsFile, let saved = SavedMeetings.load(now: now()) else { return }
        CalendarRegistry.shared.seed(from: saved.raw, order: saved.accountOrder)   // the account dots and short labels of the rows, before any read
        data.restore(saved, applying: applyCalendarChoices)
        eventsChanged()
    }

    /// `open -b` while Calendar Desk already runs (the install script, or a double-click in Applications): bring the Welcome window
    /// back while setup is unfinished, otherwise bring the Calendar window to the front (Settings & More when there is no Calendar app).
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if quitting { return true }
        if let t = hiddenStartUntil, Date() < t { return true }   // the hidden login start of the window app says hello with an `open`: stay hidden
        if Requirements.runsFromDiskImageNow(), let copy = applicationsCopy() {   // macOS handed the open of the Applications copy to this one: start that one, it takes over
            NSWorkspace.shared.openApplication(at: copy, configuration: { let c = NSWorkspace.OpenConfiguration(); c.createsNewApplicationInstance = true; return c }())
            return true
        }
        if !FirstRun.isDone { FirstRunWindow.show(); return true }   // set-up unfinished: a user launch shows the Welcome window again
        switch reopenAction(installRequested: FirstRun.installRequested, connected: ConnectFlow.isConnected(), hasVisibleWindows: flag, calendarAppSetUp: calendarAppIsSetUp()) {
        case .welcome: FirstRunWindow.show()
        case .calendarWindow: openInCalendarApp(nil)
        case .settings: SettingsWindow.show()
        }
        return true
    }

    /// The copy of this app in /Applications, if there is one (and it is not this one).
    func applicationsCopy() -> URL? {
        let url = URL(fileURLWithPath: "/Applications").appendingPathComponent(Bundle.main.bundleURL.lastPathComponent)
        return FileManager.default.fileExists(atPath: url.path) && url.path != Bundle.main.bundleURL.path ? url : nil
    }

    var gate = RefreshGate()

    /// "Refresh now": a click by the user, still at most once a minute.
    @objc func refresh() { if !poll(.manual) { refusedRefresh = true } }

    /// A read is running: a new one waits (like Windows `_reading` and Linux `_loading`). It is turned away before the gate, so the gate's
    /// minute does not start and a skipped Refresh Now is not shown as "Up to date". A tick change (.setup) asked for new data: it reads once more afterwards.
    var slot = ReadSlot()

    @discardableResult
    func poll(_ trigger: RefreshGate.Trigger) -> Bool {
        if slot.running { slot.skipped(trigger); return true }   // true: the read that runs will bring the news; nothing is refused
        guard gate.allow(trigger, at: now()) else { return false }
        slot.begin()
        let (from, to) = window()
        DispatchQueue.global(qos: .utility).async {
            let r = loadEvents(from: from, to: to)
            DispatchQueue.main.async {
                let again = self.slot.finish()
                self.finishRead(r)
                self.gate.finished(trigger, offline: r.offline, at: now())
                SettingsWindow.shared.calendarsChanged()   // the list of accounts and calendars may be new
                if again { self.poll(.setup) }
            }
        }
        return true
    }

    /// A read is done: MenuData decides, then the file follows (a good read saves, a sign-out deletes). The test modes call this too.
    func finishRead(_ r: LoadResult) {
        switch data.apply(r, at: now()) {
        case _ where !keepsFile: break
        case .save: SavedMeetings.save(raw: data.loadedRaw, source: data.source, at: data.lastUpdated ?? now())
        case .clear: SavedMeetings.clearAll()
        case .nothing: break
        }
        if r.events != nil, r.problem == nil, r.source == "calendar-app" { lastLiveRead = Date() }
        refusedRefresh = false
        eventsChanged()
    }

    /// The one place that hands the shown events on: after a read and after a tick change (the reminders hook in here).
    func eventsChanged() {
        ReminderCenter.shared.update(events: events)   // only ticked calendars remind (REQ-ACC-05)
        updateTitle()
        if menuOpen { rebuild() }   // the open menu shows the new data
    }

    /// A calendar was ticked or unticked in Settings (REQ-ACC-05): the meetings of an unticked calendar leave at once, from the data
    /// already loaded; a tick asks for a read at once (through the refresh gate and the live guard, like every read).
    var readRequests = 0   // tests (`--calendars-sim`) count the reads that were asked
    var simulating = false
    func calendarTicked(_ on: Bool) {
        events = applyCalendarChoices(loadedRaw)
        eventsChanged()
        if on { readRequests += 1; if !simulating { poll(.setup) } }
    }

    var timed: [Event] { events.filter { !$0.allDay } }
    var current: Event? { timed.first { $0.start <= now() && $0.end > now() } }
    var next: Event? { timed.first { $0.start > now() && Calendar.current.isDate($0.start, inSameDayAs: now()) } }

    var look = BarLook(text: "", symbol: defaultSymbol, tooltip: nil)
    var shownSymbol = defaultSymbol
    var symbolCache: [String: NSImage] = [:]
    let dateIcon = DateIconKeeper()

    func updateTitle() {
        look = barLook(loaded: lastUpdated != nil, failed: lastError != nil, current: current, next: next, at: now(), setUp: setUpPending)
        guard let b = item.button else { return }
        // the picture is a template image, so it follows light, dark and tinted menu bars
        if b.image == nil || shownSymbol != look.symbol {
            b.image = barImage(look.symbol, description: look.tooltip ?? "Calendar Desk")
            shownSymbol = look.symbol
        }
        b.imagePosition = look.text.isEmpty ? .imageOnly : .imageLeading
        b.title = look.text.isEmpty ? "" : " " + look.text
        b.toolTip = look.tooltip
        b.setAccessibilityLabel(look.spoken)
        ReminderCenter.shared.decorate(b, usualTitle: look.text)   // the reminder signal, while it runs
    }

    func menuWillOpen(_ menu: NSMenu) { menuOpen = true; ReminderCenter.shared.barClicked() }   // a click stops the reminder signal for good (REQ-REM-23)
    func menuDidClose(_ menu: NSMenu) { menuOpen = false }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuild()
        poll(.menuOpen)   // fresh data for the next time; at most one poll a minute
        if ProcessInfo.processInfo.environment["NEXTCAL_DEBUG"] != nil { NSLog("manly-calendar debug: menu opens") }
    }

    func symbol(_ name: String) -> NSImage? { NSImage(systemSymbolName: name, accessibilityDescription: nil) }

    /// "Refresh Now" and "Open Calendar Desk": at the foot of every menu that has events or not.
    func addRefreshAndOpen() {
        let r = NSMenuItem(title: "Refresh Now", action: #selector(refresh), keyEquivalent: "r"); r.target = self
        r.image = symbol("arrow.clockwise")
        menu.addItem(r)
        let o = NSMenuItem(title: "Open Calendar Desk", action: #selector(openCalendar), keyEquivalent: "o"); o.target = self
        o.image = symbol("calendar")
        menu.addItem(o)
        addPasskeyRow()
    }

    /// Passkeys after an update: the download's progress, its failure (with Try Again), or the restart that turns them on.
    func addPasskeyRow() {
        let s = PasskeyStatus.current
        guard let row = passkeyMenuRow(s) else { return }
        let it = NSMenuItem(title: row.title, action: row.action ? #selector(passkeyAction) : nil, keyEquivalent: ""); it.target = self
        it.image = symbol("person.badge.key")
        it.isEnabled = row.action
        menu.addItem(it)
        if let d = passkeyMenuDetail(s) { let why = NSMenuItem(title: "    " + short(d, 60), action: nil, keyEquivalent: ""); why.isEnabled = false; menu.addItem(why) }
    }
    @objc func passkeyAction() {
        switch PasskeyStatus.current {
        case .restartToUse: EngineRestart.ask()   // the same question, so the restart is never a surprise
        case .failed: DispatchQueue.global(qos: .utility).async { EngineUpdater.round(force: true) }
        default: break
        }
    }

    /// An enabled item under a status line that has a way out: sign in again.
    func addStatusAction(for line: String) {
        switch Plain.action(for: line) {
        case .signIn?:
            let it = NSMenuItem(title: Plain.signInItem, action: #selector(signInAgain), keyEquivalent: ""); it.target = self
            menu.addItem(it)
        case .turnOnLive?:
            let it = NSMenuItem(title: Plain.turnOnLiveItem, action: #selector(turnOnLive), keyEquivalent: ""); it.target = self
            menu.addItem(it)
        case .setUp?:
            let it = NSMenuItem(title: Plain.setUpItem, action: #selector(signInAgain), keyEquivalent: ""); it.target = self
            menu.addItem(it)
        case nil: break
        }
    }

    func rebuild() {
        menu.removeAllItems()
        menu.minimumWidth = 400
        guard lastUpdated != nil else {   // nothing loaded yet: explain why and offer a way out
            if setUpPending {
                let setUp = NSMenuItem(title: "Set Up Calendar Desk…", action: #selector(signInAgain), keyEquivalent: ""); setUp.target = self
                menu.addItem(setUp)
                menu.addItem(.separator())
                addRefreshAndOpen()
                menu.addItem(.separator())
                addFooter()
                return
            }
            let line = lastError ?? "Loading…"
            menu.addItem(withTitle: lastError.map { "⚠︎ \(short($0, 60))" } ?? line, action: nil, keyEquivalent: "")
            if let e = lastError { addStatusAction(for: e) }
            menu.addItem(.separator())
            addRefreshAndOpen()
            menu.addItem(.separator())
            addFooter()
            return
        }
        let cal = Calendar.current
        let days = [now(), cal.date(byAdding: .day, value: 1, to: now())!]
        // what each day lists (today also lists a meeting that began before midnight and is still running: the bar shows it as running too)
        var lists: [[Event]] = []
        for (i, day) in days.enumerated() {
            let dayEvents = events.filter { cal.isDate($0.start, inSameDayAs: day) || ($0.allDay && $0.start <= day && $0.end > cal.startOfDay(for: day))
                                            || (i == 0 && !$0.allDay && $0.start <= now() && $0.end > now()) }
            var seen = Set<String>()
            lists.append(dayEvents
                .filter { $0.allDay || $0.end > now() }   // upcoming (or running) only: finished meetings are hidden
                .sorted { ($0.allDay ? 0 : 1, $0.start) < ($1.allDay ? 0 : 1, $1.start) }
                .filter { seen.insert("\($0.uid)|\($0.start)").inserted })
        }
        let shown = MenuFit.plan(lists, budget: menuHeightBudget() - footHeight())
        plannedHeight = MenuFit.height(shown, noMeetings: lists.map { !$0.contains { !$0.allDay } }) + footHeight()
        // two or more accounts ticked: each row shows its calendar's colour dot and the account's short name (REQ-ACC-07)
        let ticked = CalendarRegistry.shared.tickedAccounts.map { $0.address }
        let labels: [String: String] = ticked.count >= 2 ? accountLabels(ticked) : [:]
        for (i, day) in days.enumerated() {
            menu.addItem(headerItem((i == 0 ? "Today" : "Tomorrow") + " · " + dayFmt.string(from: day)))
            let list = lists[i]
            for entry in shown.days[i].entries {
                let e = entry.event
                let live = !e.allDay && e.start <= now() && e.end > now()
                let when = e.allDay ? "All day" : rangeFmt.string(from: e.start, to: e.end)
                let spokenWhen = e.allDay ? "All day" : "\(timeFmt.string(from: e.start)) to \(timeFmt.string(from: e.end))"
                let who = labels[e.account]
                let text = (live ? "▸ " : "") + (who == nil ? "" : "● ") + "\(when)  \(short(e.title, who == nil ? 44 : 34))" + (who.map { "  · \($0)" } ?? "")
                let m = NSMenuItem(title: text, action: #selector(openEvent(_:)), keyEquivalent: "")   // action = keyboard fallback
                m.target = self
                let page = accountPageURL(e) ?? weekViewURL(eid: nil, start: e.start)   // no event id (ICS): just show that day's week
                let joinURL = accountJoinURL(e)   // Google Meet carries the meeting's account (REQ-ACC-08)
                m.representedObject = EventLinks(join: joinURL, page: page)
                if !e.location.isEmpty && e.joinURL == nil { m.toolTip = e.location }
                // Row click opens the event in the Calendar app; the Join button (if any) starts the call.
                m.view = EventRowView(text: text, live: live, hasJoin: e.joinURL != nil, title: e.title,
                                      spoken: (live ? "Now: " : "") + "\(spokenWhen), \(e.title)" + (who.map { ", \(e.calendarName), \($0)" } ?? "") + (e.joinURL != nil ? ", has a call" : ""),
                                      onOpen: { openInCalendarApp(page) },
                                      onJoin: { if let j = joinURL { openJoinURL(j) } },
                                      dot: who == nil ? nil : colorFromHex(e.origin.calendarColor).map { NSColor(srgbRed: $0.r, green: $0.g, blue: $0.b, alpha: 1) } ?? .secondaryLabelColor,
                                      who: who.map { "  · \($0)" })
                menu.addItem(m)
                if let url = joinURL {   // holding ⌥ turns the row into its Join action (keyboard and VoiceOver users reach Join without the pill)
                    let alt = NSMenuItem(title: "Join “\(short(e.title, 36))”", action: #selector(joinEvent(_:)), keyEquivalent: "")
                    alt.target = self; alt.representedObject = EventLinks(join: url, page: nil)
                    alt.isAlternate = true; alt.keyEquivalentModifierMask = .option
                    menu.addItem(alt)
                }
                for l in e.links.prefix(entry.links) { menu.addItem(linkItem(l)) }   // documents and links of the event, one click away
                if e.links.count > entry.links {
                    let more = NSMenuItem(title: "+\(e.links.count - entry.links) more", action: #selector(openEvent(_:)), keyEquivalent: "")
                    more.target = self; more.representedObject = EventLinks(join: nil, page: page); more.indentationLevel = 2
                    more.attributedTitle = NSAttributedString(string: more.title, attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor])
                    menu.addItem(more)
                }
            }
            if shown.days[i].cut > 0 {   // a short screen: the rest of the day is one row that opens that day in the Calendar window
                let n = shown.days[i].cut
                let more = NSMenuItem(title: "\(n) more meetings \(i == 0 ? "today" : "tomorrow")", action: #selector(openEvent(_:)), keyEquivalent: "")
                more.target = self; more.representedObject = EventLinks(join: nil, page: weekViewURL(eid: nil, start: day))
                menu.addItem(more)
            } else if !list.contains(where: { !$0.allDay }) {
                // "No more" only when the day had meetings and they are over
                let hadMeetings = events.contains { cal.isDate($0.start, inSameDayAs: day) && !$0.allDay }
                menu.addItem(withTitle: i == 0 ? (hadMeetings ? "  No more meetings today" : "  No meetings today") : "  No meetings", action: nil, keyEquivalent: "")
            }
            menu.addItem(.separator())
        }
        if let e = current ?? next, let url = accountJoinURL(e) {
            let j = NSMenuItem(title: "Join “\(short(e.title, 28))”", action: #selector(joinEvent(_:)), keyEquivalent: "j")
            j.target = self; j.representedObject = EventLinks(join: url, page: nil)
            j.image = symbol("video")
            menu.addItem(j)
        }
        addRefreshAndOpen()
        if let err = lastError {
            menu.addItem(withTitle: "⚠︎ \(short(err, 64))", action: nil, keyEquivalent: "")
            addStatusAction(for: err)
        } else {
            let src = source == "ics" ? " · private address" : ""   // live is the normal source: no words for it
            let t = timeFmt.string(from: lastUpdated ?? now())
            let text = data.offlineRow(at: now(), time: { self.timeFmt.string(from: $0) }) ?? (refusedRefresh ? Plain.upToDate(t) : "Updated \(t)\(src)")
            let u = NSMenuItem(title: text, action: #selector(statusTapped), keyEquivalent: ""); u.target = self
            u.view = StatusRowView(text: text, inset: 37)   // lines up with the foot's rows, which all carry a symbol
            menu.addItem(u)
        }
        menu.addItem(.separator())
        addFooter()
    }

    /// A day header: a small view, so its text starts where the event rows' text starts (macOS keeps an image column per section for plain items)
    /// and stays readable (a disabled plain item is drawn at 1.9:1).
    func headerItem(_ title: String) -> NSMenuItem {
        let h = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        h.view = DayHeaderView(text: title)
        return h
    }

    /// The height macOS can give the menu: the usable screen (no menu bar, no Dock). Only the running app looks at the screen;
    /// the tests set NEXTCAL_SCREEN_HEIGHT (or leave the menu uncut).
    var useRealScreen = false
    /// The height MenuFit planned for the last menu built with meetings, foot included (`--menu` prints it with NEXTCAL_MENU_FIT=1).
    var plannedHeight: CGFloat = 0
    func menuHeightBudget() -> CGFloat {
        if let t = ProcessInfo.processInfo.environment["NEXTCAL_SCREEN_HEIGHT"], let h = Double(t) { return CGFloat(h) }
        if useRealScreen, let h = NSScreen.main?.visibleFrame.height { return h }
        return .greatestFiniteMagnitude
    }
    /// The foot of the menu (Join, Refresh, Open, Updated, Check for Updates, Settings, the three links, Quit) is never cut: its height comes off the budget first.
    func footHeight() -> CGFloat {
        var items = 1 + 1 + 1 + 1 + 1 + 1 + 3 + 1 + 1   // Refresh, Open, Updated (or the error line), Check for Updates, Settings, Report a Problem, Send Feedback, the three links, Quit
        if (current ?? next)?.joinURL != nil { items += 1 }
        if lastError != nil, Plain.action(for: lastError!) != nil { items += 1 }
        if passkeyMenuRow(PasskeyStatus.current) != nil { items += passkeyMenuDetail(PasskeyStatus.current) == nil ? 1 : 2 }
        return CGFloat(items) * MenuFit.item + 3 * MenuFit.separator + MenuFit.margin
    }

    /// The end of every menu: Check for Updates…, Settings & More… (⌘,) and Quit (Check for Updates… is also in the app menus: the Calendar window's and the small one under About). Everything else lives in the Settings page.
    func addFooter() {
        let update = NSMenuItem(title: UpdateText.menuItem, action: #selector(AppUpdater.checkForUpdates), keyEquivalent: ""); update.target = AppUpdater.shared
        update.image = symbol("arrow.triangle.2.circlepath")
        menu.addItem(update)
        let settings = NSMenuItem(title: "Settings & More…", action: #selector(showSettings), keyEquivalent: ","); settings.target = self
        settings.image = symbol("gearshape")
        menu.addItem(settings)
        let report = NSMenuItem(title: "Report a Problem…", action: #selector(showReport), keyEquivalent: ""); report.target = self
        report.image = symbol("exclamationmark.bubble")
        menu.addItem(report)
        let feedback = NSMenuItem(title: Strings.sendFeedbackMenu, action: #selector(showFeedback), keyEquivalent: ""); feedback.target = self
        feedback.image = symbol("text.bubble")
        menu.addItem(feedback)
        // Manly Beach Labs: the website, X and the project on GitHub (a short section of its own, like the footer of other menu bar apps)
        menu.addItem(.separator())
        for (title, icon, url) in [("Visit Manly Beach Labs", "globe", BrandLinks.menuWebsite),
                                   ("Follow Manly Beach Labs on X", "person.badge.plus", BrandLinks.menuX),
                                   ("View Calendar Desk on GitHub", "chevron.left.forwardslash.chevron.right", BrandLinks.menuGitHub)] {
            let it = NSMenuItem(title: title, action: #selector(openLink(_:)), keyEquivalent: ""); it.target = self
            it.representedObject = url; it.toolTip = linkTooltip(url); it.image = symbol(icon)
            menu.addItem(it)
        }
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Calendar Desk", action: #selector(quitAll), keyEquivalent: "q"); quit.target = self
        quit.image = symbol("power")
        menu.addItem(quit)
    }
    /// One Quit for the whole app: the window app is asked to quit first, then this program quits.
    @objc func quitAll() {
        quitting = true
        quitCalendarWindowApp()
        NSApp.terminate(nil)
    }
    @objc func showSettings() { SettingsWindow.show() }
    @objc func showReport() { ReportFlow.problem(.menu) }
    @objc func showFeedback() { ReportFlow.feedback() }
    @objc func signInAgain() { FirstRunWindow.show(forceSignIn: true) }   // always the sign-in, even when an old cookie is still on disk
    @objc func turnOnLive() { LiveSetting.set(true); poll(.setup) }
    @objc func statusTapped() {}   // the "Updated" line is a plain, readable row; a click only closes the menu

    func linkItem(_ l: EventLink) -> NSMenuItem {
        let it = NSMenuItem(title: short(l.title, 46), action: #selector(openLink(_:)), keyEquivalent: "")
        it.target = self
        it.representedObject = l.url
        it.indentationLevel = 2
        it.toolTip = l.url.absoluteString
        it.image = linkSymbol(l.symbol)
        it.attributedTitle = NSAttributedString(string: it.title, attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor])
        return it
    }
    /// The small symbol of a link row, made once per symbol name (the menu is rebuilt at every opening).
    func linkSymbol(_ name: String) -> NSImage? {
        if let cached = symbolCache[name] { return cached }
        let img = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 11, weight: .regular))
        if let img = img { symbolCache[name] = img }
        return img
    }
    @objc func openLink(_ sender: NSMenuItem) { if let u = sender.representedObject as? URL { openLinkURL(u) } }
    @objc func openEvent(_ sender: NSMenuItem) {
        if let l = sender.representedObject as? EventLinks { openInCalendarApp(l.page) }
    }
    @objc func joinEvent(_ sender: NSMenuItem) {
        if let u = (sender.representedObject as? EventLinks)?.join { openJoinURL(u) }
    }
    @objc func openCalendar() { openInCalendarApp(nil) }
}

// MARK: - A menu that fits the screen

/// What the event part of the menu lists when the screen is short. The foot is never cut; here only the events give way.
/// Order of giving way: the documents of every meeting after the first, then the last meetings of tomorrow, then the last of today.
enum MenuFit {
    /// Row heights in points. They differ between macOS versions (a plain row is 21 pt on macOS 15 and 24 pt on macOS 27), so the running
    /// app measures them once on this Mac (`measure()`); a menu taller than the screen scrolls and hides its last rows (Quit), one a little
    /// shorter does not. `margin` is the menu's own padding above and below its rows.
    struct Rows: Equatable { var item: CGFloat, event: CGFloat, header: CGFloat, separator: CGFloat, margin: CGFloat = 0 }
    /// Used when measuring fails: the sizes of macOS 15. (A separator is about 8 pt tall; the margin was 12 and separators 10 before
    /// "Report a Problem…" took a row.)
    static let fallback = Rows(item: 21, event: 28, header: 22, separator: 8, margin: 0)
    /// NEXTCAL_MENU_ROWS="item,event,header,separator[,margin]" fixes them (the tests: "21,28,22,8", so the goldens are the same on every macOS).
    static var rows: Rows = {
        if let s = ProcessInfo.processInfo.environment["NEXTCAL_MENU_ROWS"], let r = parse(s) { return r }
        let r = measure() ?? fallback
        if ProcessInfo.processInfo.environment["NEXTCAL_DEBUG"] != nil {
            NSLog("manly-calendar debug: menu rows item=%.1f event=%.1f header=%.1f separator=%.1f margin=%.1f", r.item, r.event, r.header, r.separator, r.margin)
        }
        return r
    }()
    static var item: CGFloat { rows.item }
    static var event: CGFloat { rows.event }
    static var header: CGFloat { rows.header }
    static var separator: CGFloat { rows.separator }
    static var margin: CGFloat { rows.margin }

    static func parse(_ s: String) -> Rows? {
        let v = s.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }.map { CGFloat($0) }
        guard v.count == 4 || v.count == 5, v.allSatisfy({ $0 >= 0 && $0 < 200 }) else { return nil }
        return Rows(item: v[0], event: v[1], header: v[2], separator: v[3], margin: v.count == 5 ? v[4] : 0)
    }

    /// The real sizes on this Mac, from probe menus that are never shown: one row with a symbol (like Refresh Now), one event row (a 28 pt
    /// view, like EventRowView), a day header (a 22 pt view, like DayHeaderView) and a separator, each read as the growth of the menu's height.
    /// nil when a size looks wrong (then the fallback is used).
    static func measure() -> Rows? {
        func height(_ items: [NSMenuItem]) -> CGFloat {
            let m = NSMenu(); m.autoenablesItems = false
            items.forEach { m.addItem($0) }
            return m.size.height
        }
        func plain() -> NSMenuItem {
            let i = NSMenuItem(title: "Refresh Now", action: nil, keyEquivalent: "r")
            i.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: nil)
            return i
        }
        func viewItem(_ h: CGFloat) -> NSMenuItem {
            let i = NSMenuItem(title: "", action: nil, keyEquivalent: "")
            i.view = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: h))
            return i
        }
        let one = height([plain()])
        let item = height([plain(), plain()]) - one
        let event = height([plain(), viewItem(fallback.event)]) - one
        let header = height([plain(), viewItem(fallback.header)]) - one
        let separator = height([plain(), .separator()]) - one
        let margin = one - item
        let r = Rows(item: item, event: event, header: header, separator: separator, margin: max(0, margin))
        guard (14...48).contains(r.item), (20...60).contains(r.event), (14...48).contains(r.header), (1...30).contains(r.separator),
              margin > -1, margin < 40 else { return nil }
        return r
    }

    struct Entry { let event: Event; var links: Int }
    struct Day { var entries: [Entry]; var cut = 0 }
    struct Plan { var days: [Day] }

    static func height(_ plan: Plan, noMeetings: [Bool]) -> CGFloat {
        var h: CGFloat = 0
        for (i, d) in plan.days.enumerated() {
            h += header + separator
            for e in d.entries { h += event + CGFloat(e.links) * item + (e.event.links.count > e.links ? item : 0) }
            if d.cut > 0 || (d.entries.isEmpty && noMeetings[i]) { h += item }
        }
        return h
    }

    static func plan(_ lists: [[Event]], budget: CGFloat) -> Plan {
        var plan = Plan(days: lists.map { Day(entries: $0.map { Entry(event: $0, links: min(3, $0.links.count)) }) })
        let empty = lists.map { !$0.contains { !$0.allDay } }
        func fits() -> Bool { height(plan, noMeetings: empty) <= budget }
        if fits() { return plan }
        // 1. the documents of the meetings after the first one (their "+N more" row stays)
        var first = true
        var order: [(Int, Int)] = []
        for (d, day) in plan.days.enumerated() { for k in day.entries.indices { if first { first = false } else { order.append((d, k)) } } }
        for (d, k) in order.reversed() where !fits() { plan.days[d].entries[k].links = 0 }
        // 2. the last meetings of tomorrow, then of today: each day keeps one row "N more tomorrow" for the rest
        for d in [1, 0] {
            while !fits(), !plan.days[d].entries.isEmpty { plan.days[d].entries.removeLast(); plan.days[d].cut += 1 }
        }
        return plan
    }
}

// MARK: - One app, one Quit

/// Asks the Calendar window app (the Firefox web app) to quit, the same as its own Quit Calendar Desk. Does nothing when it is not running.
/// Tests with NEXTCAL_OPEN_LOG record it instead.
func quitCalendarWindowApp() {
    if let log = openLogFile() { appendOpenLog("quit calendar-app", to: log); return }
    guard let site = calendarSite(), let pid = runningPID(siteID: site.id) else { return }
    NSRunningApplication(processIdentifier: pid)?.terminate()
}

/// `CalendarDesk --quit` (started by the window app's quit hook with `open -g -n`): quits the running copy of this program, never shows a window, then exits.
func quitOtherCopies() {
    if let id = Bundle.main.bundleIdentifier {
        for a in NSRunningApplication.runningApplications(withBundleIdentifier: id) where a.processIdentifier != ProcessInfo.processInfo.processIdentifier { a.terminate() }
    }
}

/// At login the window app starts too, hidden and not in front (`login item` start only).
func loginStartsWindowApp(_ reason: LaunchReason, calendarAppSetUp: Bool) -> Bool { reason == .loginItem && calendarAppSetUp }
func startCalendarAppHidden() {
    if let log = openLogFile() { appendOpenLog("start calendar-app hidden", to: log); return }
    guard let site = calendarSite(), runningPID(siteID: site.id) == nil else { return }
    // Started directly, never through the app file (its starter may be ours and open Calendar Desk again), and through the same gate as
    // every other start, so a click on the menu during it cannot start a second copy. The window is hidden as soon as it shows (a request
    // to hide, which macOS may ignore: the window may then show).
    guard let bin = firefoxPWAPath() else { return }
    DispatchQueue.global(qos: .utility).async {
        gatedOpen(url: nil, appUp: { runningPID(siteID: site.id).map { calendarWindowState(pid: $0) == .visible } ?? false }) {
            Engine.coldStart(site: site, bin: bin, url: nil, hide: true)
            return true
        }
    }
}

// MARK: - The small menu of Settings and Welcome

/// What `NSApp.mainMenu` is while a Settings or Welcome window is key (nil otherwise).
enum MinimalMenu {
    static let appName = "Calendar Desk"
    /// The text outline of the menu, for the tests: "Menu > Item [key]".
    static func outline() -> [String] {
        var out: [String] = []
        for top in build().items {
            out.append(top.title.isEmpty ? (top.submenu?.title ?? "") : top.title)
            for i in top.submenu?.items ?? [] { out.append("  " + (i.isSeparatorItem ? "------" : i.title + (i.keyEquivalent.isEmpty ? "" : "   [⌘\(i.keyEquivalent)]"))) }
        }
        return out
    }
    static func build() -> NSMenu {
        let bar = NSMenu()
        func add(_ title: String, _ items: [NSMenuItem]) {
            let top = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let sub = NSMenu(title: title); items.forEach { sub.addItem($0) }
            top.submenu = sub; bar.addItem(top)
        }
        func item(_ title: String, _ action: Selector?, _ key: String = "", target: AnyObject? = nil) -> NSMenuItem {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key); i.target = target; return i
        }
        let d = NSApp.delegate as? AppDelegate
        add(appName, [
            item("About \(appName)", #selector(AppDelegate.showSettings), target: d),
            item(UpdateText.menuItem, #selector(AppUpdater.checkForUpdates), target: AppUpdater.shared),
            item("Settings & More…", #selector(AppDelegate.showSettings), ",", target: d),
            item("Report a Problem…", #selector(AppDelegate.showReport), target: d),
            item(Strings.sendFeedbackMenu, #selector(AppDelegate.showFeedback), target: d),
            .separator(),
            item("Hide \(appName)", #selector(NSApplication.hide(_:)), "h"),
            .separator(),
            item("Quit \(appName)", #selector(AppDelegate.quitAll), "q", target: d),
        ])
        add("Edit", [
            item("Cut", #selector(NSText.cut(_:)), "x"), item("Copy", #selector(NSText.copy(_:)), "c"),
            item("Paste", #selector(NSText.paste(_:)), "v"), item("Select All", #selector(NSText.selectAll(_:)), "a"),
        ])
        add("Window", [
            item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"), item("Close", #selector(NSWindow.performClose(_:)), "w"),
        ])
        return bar
    }
}
