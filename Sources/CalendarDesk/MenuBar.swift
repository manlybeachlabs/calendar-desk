import Cocoa

func short(_ s: String, _ n: Int = 24) -> String { s.count > n ? String(s.prefix(n - 1)) + "…" : s }
func duration(_ minutes: Int) -> String { minutes < 60 ? "\(minutes)m" : "\(minutes / 60)h" + (minutes % 60 == 0 ? "" : " \(minutes % 60)m") }

/// Idle icon: a beach umbrella from 05:00 until 19:00, a moon with stars otherwise. Pure, so the tests can fake the clock.
func idleSymbol(at date: Date) -> String {
    let hour = Calendar.current.component(.hour, from: date)
    return (5..<19).contains(hour) ? "beach.umbrella.fill" : "moon.stars.fill"
}
/// One formatter for the whole run (the title is refreshed every 20 seconds).
let barTimeFormatter: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm"; return f }()
let idleTooltip = "No more meetings today"
let defaultSymbol = "calendar"

/// What the menu bar item shows: some text next to the calendar symbol, or, with no meeting left today, no text and the idle symbol.
struct BarLook: Equatable {
    var text: String        // empty = icon only
    var symbol: String
    var tooltip: String?
}

/// `loaded`: events were fetched at least once. `failed`: the last fetch failed. `current`/`next`: the running meeting, the next one today.
func barLook(loaded: Bool, failed: Bool, current: Event?, next: Event?, at t: Date) -> BarLook {
    if !loaded { return BarLook(text: failed ? "Not connected" : "Loading…", symbol: defaultSymbol, tooltip: nil) }
    if let c = current { return BarLook(text: "▸ \(short(c.title, 16)) · \(duration(max(1, Int(ceil(c.end.timeIntervalSince(t) / 60)))))", symbol: defaultSymbol, tooltip: nil) }   // ▸ = running, time = left
    if let n = next {
        let m = Int(ceil(n.start.timeIntervalSince(t) / 60))
        return BarLook(text: "\(short(n.title, 16)) · " + (m <= 60 ? "\(m)m" : barTimeFormatter.string(from: n.start)), symbol: defaultSymbol, tooltip: nil)
    }
    return BarLook(text: "", symbol: idleSymbol(at: t), tooltip: idleTooltip)   // nothing left today: no text, just the fun icon
}

/// The menu bar item: loads events, keeps the title fresh and builds the menu.
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let menu = NSMenu()
    var events: [Event] = []
    var lastUpdated: Date?
    var lastError: String?
    var source: String?
    let timeFmt: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm"; return f }()
    let dayFmt: DateFormatter = { let f = DateFormatter(); f.dateFormat = "EEE d MMM"; return f }()

    func applicationWillTerminate(_ n: Notification) { gateCleanup() }   // the page hashes do not stay on disk after quit

    /// Posted to the copy that is already running when a second copy is started with --show-settings (see below).
    static let showSettingsName = Notification.Name("com.manlybeachlabs.calendar.show-settings")

    func applicationDidFinishLaunching(_ n: Notification) {
        // One copy only: a second one (another copy of the app, or a start from the Calendar app's menu) hands over and quits.
        if let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id).contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) {
            if CommandLine.arguments.contains("--show-settings") {
                DistributedNotificationCenter.default().postNotificationName(AppDelegate.showSettingsName, object: nil, userInfo: nil, deliverImmediately: true)
            }
            exit(0)
        }
        DistributedNotificationCenter.default().addObserver(forName: AppDelegate.showSettingsName, object: nil, queue: .main) { _ in SettingsWindow.show() }
        menu.delegate = self
        item.menu = menu
        if let b = item.button {
            let img = NSImage(systemSymbolName: defaultSymbol, accessibilityDescription: "Calendar Desk")
            img?.isTemplate = true
            b.image = img
            b.imagePosition = .imageLeading
        }
        item.autosaveName = "manly-calendar"
        item.isVisible = true
        poll(.start)
        updateTitle()
        dateIcon.start()
        let welcome = FirstRunWindow()
        welcome.onChanged = { [weak self] in self?.poll(.setup) }
        welcome.currentSource = { [weak self] in self?.source }
        FirstRunWindow.shared = welcome
        SettingsWindow.shared.onChanged = { [weak self] in self?.poll(.setup) }
        if !FirstRun.isDone { FirstRun.markDone(); FirstRunWindow.show() }   // the first time only; Settings & About… opens it again
        else if FirstRun.installRequested, !ConnectFlow.isConnected() { FirstRunWindow.show() }   // the Terminal install ended and started Calendar Desk again
        let reason = launchReason(arguments: CommandLine.arguments, launchedAsLoginItem: launchedAsLoginItem())
        if reason == .showSettings { SettingsWindow.show() }   // from the Calendar app's "Calendar Desk Settings…"
        // Opening Calendar Desk opens the app: the Calendar window (not at login, not for the settings, not before the Welcome window has set it up).
        if launchOpensCalendarWindow(reason, calendarAppSetUp: calendarAppIsSetUp()) { openInCalendarApp(nil) }   // (a cold start renames the Calendar app first)
        else { DispatchQueue.global(qos: .utility).async { CalendarAppName.ensure() } }   // an earlier build named it "Google Calendar"
        if ProcessInfo.processInfo.environment["NEXTCAL_DEBUG"] != nil {
            for t in [1.0, 4.0, 8.0] { DispatchQueue.main.asyncAfter(deadline: .now() + t) {
                let w = self.item.button?.window
                NSLog("manly-calendar debug: visible=%d windowNumber=%d windowFrame=%@ title=%@", self.item.isVisible ? 1 : 0, w?.windowNumber ?? -1, String(describing: w?.frame), self.item.button?.title ?? "nil")
            } }
        }
        Timer.scheduledTimer(withTimeInterval: RefreshGate.timerInterval, repeats: true) { [weak self] _ in self?.poll(.timer) }   // live mode is polled gently: every 5 minutes
        Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in self?.updateTitle() }
    }

    /// `open -b` while Calendar Desk already runs (the install script, or a double-click in Applications): bring the Welcome window
    /// back while setup is unfinished, otherwise bring the Calendar window to the front (Settings & About when there is no Calendar app).
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        switch reopenAction(installRequested: FirstRun.installRequested, connected: ConnectFlow.isConnected(), hasVisibleWindows: flag, calendarAppSetUp: calendarAppIsSetUp()) {
        case .welcome: FirstRunWindow.show()
        case .calendarWindow: openInCalendarApp(nil)
        case .settings: SettingsWindow.show()
        }
        return true
    }

    var gate = RefreshGate()

    /// "Refresh now": a click by the user, still at most once a minute.
    @objc func refresh() { poll(.manual) }

    func poll(_ trigger: RefreshGate.Trigger) {
        guard gate.allow(trigger, at: now()) else { return }
        let (from, to) = window()
        DispatchQueue.global(qos: .utility).async {
            let r = loadEvents(from: from, to: to)
            DispatchQueue.main.async {
                if let ev = r.events { self.events = ev; self.lastUpdated = Date(); self.source = r.source }
                self.lastError = r.problem
                self.updateTitle()
            }
        }
    }

    var timed: [Event] { events.filter { !$0.allDay } }
    var current: Event? { timed.first { $0.start <= now() && $0.end > now() } }
    var next: Event? { timed.first { $0.start > now() && Calendar.current.isDate($0.start, inSameDayAs: now()) } }

    var look = BarLook(text: "", symbol: defaultSymbol, tooltip: nil)
    var shownSymbol = defaultSymbol
    var symbolCache: [String: NSImage] = [:]
    let dateIcon = DateIconKeeper()

    func updateTitle() {
        look = barLook(loaded: lastUpdated != nil, failed: lastError != nil, current: current, next: next, at: now())
        guard let b = item.button else { return }
        // the symbol is a template image, so it follows light, dark and tinted menu bars
        if b.image == nil || shownSymbol != look.symbol {
            let img = NSImage(systemSymbolName: look.symbol, accessibilityDescription: look.tooltip ?? "Calendar Desk")
            img?.isTemplate = true
            b.image = img
            shownSymbol = look.symbol
        }
        b.imagePosition = look.text.isEmpty ? .imageOnly : .imageLeading
        b.title = look.text.isEmpty ? "" : " " + look.text
        b.toolTip = look.tooltip
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuild()
        poll(.menuOpen)   // fresh data for the next time; at most one poll a minute
        if ProcessInfo.processInfo.environment["NEXTCAL_DEBUG"] != nil { NSLog("manly-calendar debug: menu opens") }
    }

    func rebuild() {
        menu.removeAllItems()
        menu.minimumWidth = 400
        guard lastUpdated != nil else {   // nothing loaded yet: explain why and offer a way out
            menu.addItem(withTitle: lastError.map { "⚠︎ \(short($0, 60))" } ?? "Loading…", action: nil, keyEquivalent: "")
            menu.addItem(.separator())
            let r = NSMenuItem(title: "Refresh now", action: #selector(refresh), keyEquivalent: "r"); r.target = self
            menu.addItem(r)
            let o = NSMenuItem(title: "Open Google Calendar", action: #selector(openCalendar), keyEquivalent: "o"); o.target = self
            menu.addItem(o)
            menu.addItem(.separator())
            addFooter()
            return
        }
        let cal = Calendar.current
        let days = [now(), cal.date(byAdding: .day, value: 1, to: now())!]
        for (i, day) in days.enumerated() {
            // today also lists a meeting that began before midnight and is still running (the bar shows it as running too)
            let list = events.filter { cal.isDate($0.start, inSameDayAs: day) || ($0.allDay && $0.start <= day && $0.end > cal.startOfDay(for: day))
                                       || (i == 0 && !$0.allDay && $0.start <= now() && $0.end > now()) }
                .filter { $0.allDay || $0.end > now() }   // upcoming (or running) only: finished meetings are hidden
                .sorted { ($0.allDay ? 0 : 1, $0.start) < ($1.allDay ? 0 : 1, $1.start) }
            let head = NSMenuItem(title: (i == 0 ? "Today" : "Tomorrow") + " · " + dayFmt.string(from: day), action: nil, keyEquivalent: "")
            head.attributedTitle = NSAttributedString(string: head.title, attributes: [.font: NSFont.boldSystemFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor])
            menu.addItem(head)
            var seen = Set<String>()
            for e in list where seen.insert("\(e.uid)|\(e.start)").inserted {
                let live = !e.allDay && e.start <= now() && e.end > now()
                let when = e.allDay ? "All day" : "\(timeFmt.string(from: e.start))–\(timeFmt.string(from: e.end))"
                let text = (live ? "▸ " : "") + "\(when)  \(short(e.title, 44))"
                let m = NSMenuItem(title: text, action: #selector(openEvent(_:)), keyEquivalent: "")   // action = keyboard fallback
                m.target = self
                let page = e.pageURL ?? weekViewURL(eid: nil, start: e.start)   // no event id (ICS): just show that day's week
                m.representedObject = EventLinks(join: e.joinURL, page: page)
                if !e.location.isEmpty && e.joinURL == nil { m.toolTip = e.location }
                // Row click opens the event in the Calendar app; the Join button (if any) starts the call.
                m.view = EventRowView(text: text, live: live, hasJoin: e.joinURL != nil,
                                      onOpen: { openInCalendarApp(page) },
                                      onJoin: { if let j = e.joinURL { openJoinURL(j) } })
                menu.addItem(m)
                for l in e.links.prefix(3) { menu.addItem(linkItem(l)) }   // documents and links of the event, one click away
                if e.links.count > 3 {
                    let more = NSMenuItem(title: "+\(e.links.count - 3) more", action: #selector(openEvent(_:)), keyEquivalent: "")
                    more.target = self; more.representedObject = EventLinks(join: nil, page: page); more.indentationLevel = 2
                    more.attributedTitle = NSAttributedString(string: more.title, attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.tertiaryLabelColor])
                    menu.addItem(more)
                }
            }
            if !list.contains(where: { !$0.allDay }) {
                menu.addItem(withTitle: i == 0 ? "  No more meetings today" : "  No meetings", action: nil, keyEquivalent: "")
            }
            menu.addItem(.separator())
        }
        if let e = current ?? next, let url = e.joinURL {
            let j = NSMenuItem(title: "Join “\(short(e.title, 28))”", action: #selector(joinEvent(_:)), keyEquivalent: "j")
            j.target = self; j.representedObject = EventLinks(join: url, page: nil)
            menu.addItem(j)
        }
        let r = NSMenuItem(title: "Refresh now", action: #selector(refresh), keyEquivalent: "r"); r.target = self
        menu.addItem(r)
        let open = NSMenuItem(title: "Open Google Calendar", action: #selector(openCalendar), keyEquivalent: "o"); open.target = self
        menu.addItem(open)
        let src = source == "ics" ? "private address" : "live updates"
        let status = lastError.map { "⚠︎ \(short($0, 64))" } ?? "Updated \(timeFmt.string(from: lastUpdated ?? now())) · \(src)"
        menu.addItem(withTitle: status, action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        addFooter()
    }

    /// The end of every menu: Settings & About… (⌘,) and Quit. Everything else lives in the Settings page.
    func addFooter() {
        let settings = NSMenuItem(title: "Settings & About…", action: #selector(showSettings), keyEquivalent: ","); settings.target = self
        menu.addItem(settings)
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }
    @objc func showSettings() { SettingsWindow.show() }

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
