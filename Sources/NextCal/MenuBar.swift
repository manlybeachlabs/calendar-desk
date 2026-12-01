import Cocoa

func short(_ s: String, _ n: Int = 24) -> String { s.count > n ? String(s.prefix(n - 1)) + "…" : s }
func duration(_ minutes: Int) -> String { minutes < 60 ? "\(minutes)m" : "\(minutes / 60)h" + (minutes % 60 == 0 ? "" : " \(minutes % 60)m") }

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

    func applicationDidFinishLaunching(_ n: Notification) {
        menu.delegate = self
        item.menu = menu
        if let b = item.button {
            let img = NSImage(systemSymbolName: "calendar", accessibilityDescription: "Calendar")
            img?.isTemplate = true
            b.image = img
            b.imagePosition = .imageLeading
        }
        item.autosaveName = "nextcal"
        item.isVisible = true
        refresh()
        updateTitle()
        if ProcessInfo.processInfo.environment["NEXTCAL_DEBUG"] != nil {
            for t in [1.0, 4.0, 8.0] { DispatchQueue.main.asyncAfter(deadline: .now() + t) {
                let w = self.item.button?.window
                NSLog("nextcal debug: visible=%d windowFrame=%@ title=%@", self.item.isVisible ? 1 : 0, String(describing: w?.frame), self.item.button?.title ?? "nil")
            } }
        }
        Timer.scheduledTimer(withTimeInterval: 120, repeats: true) { [weak self] _ in self?.refresh() }
        Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in self?.updateTitle() }
    }

    @objc func refresh() {
        let (from, to) = window()
        DispatchQueue.global(qos: .utility).async {
            let r = loadEvents(from: from, to: to)
            DispatchQueue.main.async {
                if let ev = r.events { self.events = ev; self.lastUpdated = Date(); self.source = r.source }
                self.lastError = r.errors.isEmpty ? (r.events == nil ? "No calendar source available" : nil) : r.errors.joined(separator: "; ")
                self.updateTitle()
            }
        }
    }

    var timed: [Event] { events.filter { !$0.allDay } }
    var current: Event? { timed.first { $0.start <= now() && $0.end > now() } }
    var next: Event? { timed.first { $0.start > now() && Calendar.current.isDateInToday($0.start) } }

    func updateTitle() {
        let t = now()
        var text = ""
        if lastUpdated == nil { text = lastError == nil ? "Loading…" : "Not connected" }
        else if let c = current { text = "▸ \(short(c.title, 16)) · \(duration(max(1, Int(ceil(c.end.timeIntervalSince(t) / 60)))))" }   // ▸ = running, time = left
        else if let n = next {
            let m = Int(ceil(n.start.timeIntervalSince(t) / 60))
            text = "\(short(n.title, 16)) · " + (m <= 60 ? "\(m)m" : timeFmt.string(from: n.start))
        } else { text = "No more meetings" }   // kept short: a crowded menu bar hides long items; the menu says "today"
        item.button?.title = " " + text
    }

    func menuNeedsUpdate(_ menu: NSMenu) { rebuild() }

    func rebuild() {
        menu.removeAllItems()
        menu.minimumWidth = 400
        guard lastUpdated != nil else {   // nothing loaded yet: explain why and offer a way out
            menu.addItem(withTitle: lastError.map { "⚠︎ \(short($0, 60))" } ?? "Loading…", action: nil, keyEquivalent: "")
            menu.addItem(.separator())
            let o = NSMenuItem(title: "Open the Calendar app (sign in to Google)", action: #selector(openCalendar), keyEquivalent: "o"); o.target = self
            menu.addItem(o)
            let r = NSMenuItem(title: "Refresh now", action: #selector(refresh), keyEquivalent: "r"); r.target = self
            menu.addItem(r)
            let c = NSMenuItem(title: "Fallback: use ICS address from clipboard", action: #selector(useClipboardICS), keyEquivalent: ""); c.target = self
            menu.addItem(c)
            menu.addItem(.separator())
            menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            return
        }
        let cal = Calendar.current
        let days = [now(), cal.date(byAdding: .day, value: 1, to: now())!]
        for (i, day) in days.enumerated() {
            let list = events.filter { cal.isDate($0.start, inSameDayAs: day) || ($0.allDay && $0.start <= day && $0.end > cal.startOfDay(for: day)) }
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
                                      onJoin: { if let j = e.joinURL { openInCalendarApp(j) } })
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
        let open = NSMenuItem(title: "Open Google Calendar", action: #selector(openCalendar), keyEquivalent: "o"); open.target = self
        menu.addItem(open)
        let r = NSMenuItem(title: "Refresh now", action: #selector(refresh), keyEquivalent: "r"); r.target = self
        menu.addItem(r)
        let src = source == "ics" ? "ICS" : "Calendar app"
        let status = lastError.map { "⚠︎ \(short($0, 46)) (using \(src))" } ?? "Updated \(timeFmt.string(from: lastUpdated ?? now())) · \(src)"
        menu.addItem(withTitle: status, action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    func linkItem(_ l: EventLink) -> NSMenuItem {
        let it = NSMenuItem(title: short(l.title, 46), action: #selector(openLink(_:)), keyEquivalent: "")
        it.target = self
        it.representedObject = l.url
        it.indentationLevel = 2
        it.toolTip = l.url.absoluteString
        it.image = NSImage(systemSymbolName: l.symbol, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 11, weight: .regular))
        it.attributedTitle = NSAttributedString(string: it.title, attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor])
        return it
    }
    @objc func openLink(_ sender: NSMenuItem) { if let u = sender.representedObject as? URL { openLinkURL(u) } }
    @objc func openEvent(_ sender: NSMenuItem) {
        if let l = sender.representedObject as? EventLinks { openInCalendarApp(l.page) }
    }
    @objc func joinEvent(_ sender: NSMenuItem) {
        if let u = (sender.representedObject as? EventLinks)?.join { openInCalendarApp(u) }
    }
    @objc func openCalendar() { openInCalendarApp(nil) }
    /// Fallback source: the secret iCal address copied from Google Calendar settings. Saved privately, never shown.
    @objc func useClipboardICS() {
        let s = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard s.hasPrefix("https://calendar.google.com/calendar/ical/"), s.hasSuffix(".ics") else {
            NSApp.activate(ignoringOtherApps: true)
            let a = NSAlert()
            a.messageText = "The clipboard has no ICS address"
            a.informativeText = "In Google Calendar open Settings, pick your calendar, copy \"Secret address in iCal format\", then choose this item again."
            a.runModal()
            return
        }
        writePrivate(Data(s.utf8), to: Config.dir.appendingPathComponent("ics-url.txt"))
        refresh()
    }
}

