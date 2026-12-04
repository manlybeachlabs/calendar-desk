import Foundation
import Carbon.HIToolbox

// MARK: - `CalendarDesk --reminder-plan` (tests and debugging; no window)
//
//   CalendarDesk --reminder-plan --steps "09:57:00; 09:58:00; click-bar@09:59:10; ..."     (or NEXTCAL_REMINDER_STEPS, or --steps-file <file>)
//
// Events come from the usual providers (NEXTCAL_ICS_FILE), the day from NEXTCAL_NOW, settings and state from NEXTCAL_HOME.
// Steps are separated by `;` or new lines; `#` starts a comment. Each step prints the state it leads to: notice rows with their
// pills, the menu bar signal and title, the full-screen card, the sound, the next mark and why things changed.
//
//   HH:MM[:SS]                   set the clock (a jump over a sleep is just a later time) and look
//   HH:MM:SS..HH:MM:SS/20s       look every 20 s in that range (units s or m)
//   notice join [N]              Join row N of the notice (default 1), notice open [N] = Open Event, notice dismiss [N]
//   notice dismiss-all           Dismiss All
//   notice details [N]          a click on the row itself (not a button): opens the event, the notice stays
//   full join [N] | full open [N] | full dismiss | full snooze     buttons of the full-screen card
//   full settings | full link    the Settings button or a link at the foot of the card: the card closes, its meetings move to the notice
//   key return|2|3|esc|s[@secs]  a key on the card, `secs` after it appeared (default: now minus when it appeared); under 0.6 is ignored
//   click-bar                    a click on the menu bar item (stops the signal of the signalled meetings for good)
//   display-sleep | display-wake | lock | unlock      marks are held while the display sleeps or the screen is locked
//   mic-on | mic-off             the default input is (not) running
//   settings lead=off|0|1|2|5|10 animate=on|off cover=on|off mic=on|off sound=none|Glass|Ping|Tink     saved to reminders.json
//   settings shortcut=<ctrl+alt+shift+meta+key>|off     the join shortcut (REQ-KEY-05); from the first such setting or step every look prints a "shortcut:" line
//   shortcut-taken               the next registration fails: another app holds the keys
//   shortcut                     press the join shortcut: joins the target (REQ-KEY-02, 03) when held, else "not held"
//   settings-file damaged|delete the file is damaged or gone: defaults
//   label calendar=Work account=me@example.com   put that calendar and account on every meeting (as the accounts work does)
//   reload <file>                read another ICS file (a calendar change between two reads); relative names are in shared/tests/fixtures
//   relaunch                     a new run of the app: settings and acted-on list come from the files, as launch rules apply
//   Any action can end with @HH:MM:SS to set the clock first (click-bar@09:59:10).
// With --log (or NEXTCAL_REMINDER_PLAN_LOG=1) each reminder that appears also prints the line the app writes to its log.

enum ReminderPlanMode {
    static let tf: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm:ss"; f.locale = Locale(identifier: "en_US_POSIX"); return f }()

    static func run(arguments: [String]) -> Int32 {
        var text = ProcessInfo.processInfo.environment["NEXTCAL_REMINDER_STEPS"] ?? ""
        if let i = arguments.firstIndex(of: "--steps"), i + 1 < arguments.count { text = arguments[i + 1] }
        if let i = arguments.firstIndex(of: "--steps-file"), i + 1 < arguments.count { text = (try? String(contentsOfFile: arguments[i + 1], encoding: .utf8)) ?? "" }
        let steps = text.split(whereSeparator: { $0 == ";" || $0 == "\n" }).map { s -> String in
            var t = String(s); if let h = t.firstIndex(of: "#") { t = String(t[..<h]) }
            return t.trimmingCharacters(in: .whitespaces)
        }.filter { !$0.isEmpty }
        let log = FileManager.default.temporaryDirectory.appendingPathComponent("reminder-plan-opens-\(getpid()).log")
        try? FileManager.default.removeItem(at: log)
        setenv("NEXTCAL_OPEN_LOG", log.path, 1)   // Join and Open Event are recorded, never opened
        defer { try? FileManager.default.removeItem(at: log) }

        let day = Calendar.current.startOfDay(for: now())
        var clock = now()
        var settings = ReminderSettingsStore.load()
        var engine = ReminderEngine(state: ReminderStateStore.load())
        var env = ReminderEnv()
        var lease = ShortcutLease()
        var shortcutLine = false, nextTaken = false
        var events: [Event] = []
        var label: (calendar: String, account: String)?
        let logLines = arguments.contains("--log") || ProcessInfo.processInfo.environment["NEXTCAL_REMINDER_PLAN_LOG"] != nil
        func load() {
            let (from, to) = window()
            // as the menu does: the saved list first (a read that finds no network keeps it), then the read; nothing is written here
            var shown = MenuData()
            if let saved = SavedMeetings.load(now: now()) { shown.restore(saved, applying: applyCalendarChoices) }
            _ = shown.apply(loadEvents(from: from, to: to), at: now())
            events = ICSOriginShim.annotate(shown.events)
            if let l = label { events = events.map { var e = $0; e.origin.calendarName = l.calendar; e.origin.account = l.account; return e } }
        }
        func parseTime(_ s: String) -> Date? {
            let p = s.split(separator: ":").compactMap { Double($0) }
            guard p.count >= 2 else { return nil }
            return day.addingTimeInterval(p[0] * 3600 + p[1] * 60 + (p.count > 2 ? p[2] : 0))
        }
        func rowText(_ r: ReminderRow) -> String { "\(r.title) (\(r.detail)) \"\(r.pill)\" " + (r.service.map { "[Join \($0)]" } ?? "[Open Event, No call link]") }
        func show(_ header: String, _ extra: [String] = []) {
            let o = engine.evaluate(now: clock, events: events, settings: settings, env: env)
            if engine.takeStateChanged() { ReminderStateStore.save(engine.state) }
            switch lease.step(want: JoinShortcut.shouldHold(settings, o), shortcut: settings.joinShortcut) {
            case .register, .releaseThenRegister: lease.result(ok: !nextTaken); nextTaken = false
            case .release, .none: break
            }
            print("\(tf.string(from: clock))\(header.isEmpty ? "" : " \(header)")")
            for l in extra { print("    \(l)") }
            let rows = o.notice.map(rowText) + (o.noticeMore > 0 ? ["+\(o.noticeMore) more · open the menu"] : [])
            print("    notice: " + (rows.isEmpty ? "-" : rows.joined(separator: " | ")) + (rows.count > 1 || o.noticeMore > 0 ? "   [Dismiss All]" : (rows.isEmpty ? "" : "   [Dismiss]")))
            print("    bar: " + (o.signal == .none ? "none (usual title)" : "\(o.signal.rawValue) \"\((o.barTitle ?? "").replacingOccurrences(of: isolateStart, with: "").replacingOccurrences(of: isolateEnd, with: ""))\"") + "   full: " + (o.full.map { c in
                (c.rows.count > 1 ? "\(c.rows.count) MEETINGS STARTING NOW" : "STARTING NOW") + ": " + c.rows.enumerated().map { "\($0.offset == 0 ? "return" : "\($0.offset + 1)")=\($0.element.service.map { "Join \($0)" } ?? "Open Event") \($0.element.title)" }.joined(separator: ", ")
                + (c.more > 0 ? ", +\(c.more) more · open the menu" : "") + "; esc=Dismiss" + (c.rows.count > 1 ? " All" : "") + (c.canSnooze ? ", s=Snooze 1 minute" : "") } ?? "-"))
            if shortcutLine { print("    shortcut: " + lease.line(shortcutOff: settings.joinShortcut == nil)) }
            print("    sound: \(o.sound ?? "-")   next: " + (o.next.map { "\(tf.string(from: $0.date)) \($0.what)" } ?? "-"))
            if !o.why.isEmpty { for w in o.why { print("    why: \(w)") } }
            if logLines { for e in o.shown { print("    log: " + ReminderLog.line(kind: e.kind, key: e.key, mark: e.scheduled, shown: clock)) } }
        }
        func opened() -> [String] {
            let t = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
            try? FileManager.default.removeItem(at: log)
            return t.split(separator: "\n").map { "opens: \($0)" }
        }
        /// The row N of the notice or the card as an event.
        func target(_ kind: String, _ n: Int) -> (ReminderRow, Event)? {
            let rows = kind == "full" ? (engine.lastOutput.full?.rows ?? []) : engine.lastOutput.notice
            guard n >= 1, n <= rows.count, let e = engine.event(rows[n - 1].key) else { return nil }
            return (rows[n - 1], e)
        }
        func open(_ e: Event, join: Bool) { reminderOpen(e, join: join) }
        func fixture(_ name: String) -> String {
            name.contains("/") ? name : "../../shared/tests/fixtures/\(name)"
        }

        load()
        print("plan: \(events.count) events, settings \(settings.summary)")

        for raw in steps {
            var step = raw
            var at: Date?
            // `action@HH:MM:SS` sets the clock first (a key's `@secs` has no colon)
            if let r = step.range(of: "@", options: .backwards), step[r.upperBound...].contains(":"), let d = parseTime(String(step[r.upperBound...])) {
                at = d; step = String(step[..<r.lowerBound]).trimmingCharacters(in: .whitespaces)
            }
            if let d = at { clock = d }
            let w = step.split(separator: " ").map(String.init)
            guard let head = w.first else { continue }
            // a plain time, or a range of times
            if head.first?.isNumber == true, let range = step.range(of: "..") {
                let from = parseTime(String(step[..<range.lowerBound])), rest = step[range.upperBound...].split(separator: "/")
                let unit = rest.count > 1 ? String(rest[1]) : "60s"
                let stride = (Double(unit.dropLast()) ?? 60) * (unit.hasSuffix("m") ? 60 : 1)
                if let a = from, let b = parseTime(String(rest[0])), stride > 0 {
                    var t = a; while t <= b { clock = t; show(""); t = t.addingTimeInterval(stride) }
                }
                continue
            }
            if let d = parseTime(head), w.count == 1 { clock = d; show(""); continue }
            if at != nil { show("") }   // the state at that moment, then the action
            var extra: [String] = []
            switch head {
            case "notice", "full":
                let sub = w.count > 1 ? w[1] : "", n = w.count > 2 ? Int(w[2]) ?? 1 : 1
                let cardKeys = (engine.lastOutput.full?.rows ?? []).map { $0.key }
                switch (head, sub) {
                case ("notice", "join"), ("notice", "open"), ("full", "join"), ("full", "open"):
                    if let (row, e) = target(head, n) {
                        open(e, join: sub == "join")
                        if head == "full" { engine.joinedFromCard(row.key, cardKeys: cardKeys, at: clock) } else { engine.acted([row.key], at: clock) }
                        extra += opened()
                    } else { extra.append("no such row") }
                case ("notice", "dismiss"):
                    if let (row, _) = target("notice", n) { engine.acted([row.key], at: clock) } else { extra.append("no such row") }
                case ("notice", "dismiss-all"): engine.acted(engine.lastOutput.noticeKeys, at: clock)
                case ("full", "dismiss"): engine.dismissCard(cardKeys, at: clock)
                case ("full", "settings"), ("full", "link"):
                    if engine.lastOutput.full != nil { engine.fullToNotice(cardKeys) } else { extra.append("no full-screen card") }
                case ("notice", "details"):
                    if let (row, e) = target("notice", n) { _ = row; open(e, join: false); extra += opened(); extra.append("the notice stays (details are not acted on)") } else { extra.append("no such row") }
                case ("full", "snooze"):
                    if engine.lastOutput.full?.canSnooze == true { engine.snooze(cardKeys, at: clock) } else { extra.append("no Snooze on this card") }
                default: extra.append("unknown step")
                }
            case "key":
                let spec = (w.count > 1 ? w[1] : "").split(separator: "@", maxSplits: 1).map(String.init)
                let since = spec.count > 1 ? Double(spec[1]) ?? 0 : clock.timeIntervalSince(engine.fullShownAt ?? clock)
                if let card = engine.lastOutput.full {
                    let a = fullScreenKeyAction(spec.first ?? "", rows: card.rows.count, canSnooze: card.canSnooze, sinceShown: since)
                    let keys = card.rows.map { $0.key }
                    switch a {
                    case .ignored: extra.append("key \(spec.first ?? "") \(since)s after the card appeared: ignored")
                    case .dismiss: engine.dismissCard(keys, at: clock); extra.append("key esc: Dismiss" + (keys.count > 1 ? " All" : ""))
                    case .snooze: engine.snooze(keys, at: clock); extra.append("key s: Snooze 1 minute")
                    case .settings: engine.fullToNotice(keys); extra.append("key ,: Settings (opens Settings & More at Reminders; the meetings move to the notice)")
                    case .join(let i):
                        extra.append("key \(spec.first ?? ""): \(card.rows[i].service == nil ? "Open Event" : "Join") \(card.rows[i].title)")
                        if let e = engine.event(keys[i]) { open(e, join: true) }
                        engine.joinedFromCard(keys[i], cardKeys: keys, at: clock); extra += opened()
                    }
                } else { extra.append("key \(spec.first ?? ""): no full-screen card (ignored)") }
            case "shortcut-taken": nextTaken = true; shortcutLine = true; extra.append("the next registration of the shortcut fails (another app holds it)")
            case "shortcut":
                shortcutLine = true
                if lease.held != nil, let t = JoinShortcut.target(engine.lastOutput), let e = engine.event(t.key) {
                    open(e, join: t.hasCall)
                    engine.joinedByShortcut(t.key, cardKeys: (engine.lastOutput.full?.rows ?? []).map { $0.key }, at: clock)
                    extra += opened()
                } else { extra.append("shortcut pressed: not held, the keys go to the app in front") }
            case "click-bar": engine.clickedBar(at: clock)
            case "display-sleep", "lock": env.displayAsleep = true
            case "display-wake", "unlock": env.displayAsleep = false
            case "mic-on": env.micInUse = true
            case "mic-off": env.micInUse = false
            case "settings":
                var s = settings
                for kv in w.dropFirst() {
                    let p = kv.split(separator: "=", maxSplits: 1).map(String.init); guard p.count == 2 else { continue }
                    switch p[0] {
                    case "lead": s.leadMinutes = p[1] == "off" ? nil : Int(p[1])
                    case "animate": s.animateBar = p[1] == "on"
                    case "cover": s.coverScreen = p[1] == "on"; s.coverChosen = true
                    case "mic": s.notWhileMicInUse = p[1] == "on"
                    case "sound": s.sound = p[1] == "none" ? "No sound" : p[1]
                    case "shortcut": s.joinShortcut = p[1] == "off" ? nil : (Shortcut.parse(p[1]) ?? s.joinShortcut); s.joinShortcutChosen = true; shortcutLine = true
                    default: break
                    }
                }
                ReminderSettingsStore.save(s); settings = ReminderSettingsStore.load()
                extra.append("settings saved and read back: \(settings.summary)")
            case "settings-file":
                if w.count > 1, w[1] == "damaged" { try? Data("{ not json".utf8).write(to: ReminderSettingsStore.file) }
                else { try? FileManager.default.removeItem(at: ReminderSettingsStore.file) }
                settings = ReminderSettingsStore.load()
                extra.append("settings file \(w.count > 1 ? w[1] : "?"): \(settings.summary)")
            case "label":   // calendar and account of every meeting from here on (what the accounts work puts on events): label calendar=Work account=me@example.com
                var l = label ?? ("", "")
                for kv in w.dropFirst() { let p = kv.split(separator: "=", maxSplits: 1).map(String.init); if p.count == 2 { if p[0] == "calendar" { l.calendar = p[1] } else if p[0] == "account" { l.account = p[1] } } }
                label = l; load(); extra.append("labelled: \(l.calendar) · \(l.account)")
            case "reload":
                setenv("NEXTCAL_ICS_FILE", fixture(w.count > 1 ? w[1] : ""), 1)
                load(); extra.append("read \(w.count > 1 ? w[1] : ""): \(events.count) events")
            case "relaunch":
                settings = ReminderSettingsStore.load()
                engine = ReminderEngine(state: ReminderStateStore.load())
                env = ReminderEnv(); lease = ShortcutLease(); nextTaken = false
                load(); extra.append("relaunched: settings \(settings.summary), acted on \(engine.state.acted.count)")
            default: extra.append("unknown step \"\(head)\"")
            }
            show(raw, extra)
        }
        return 0
    }
}

extension ReminderPlanMode {
    /// `CalendarDesk --reminder-keys`: the key table of the full-screen card (REQ-REM-32).
    static func keyTable() -> [String] {
        func name(_ a: FullScreenAction) -> String {
            switch a { case .join(let i): return "Join \(i + 1)"; case .dismiss: return "Dismiss"; case .snooze: return "Snooze"; case .settings: return "Settings"; case .ignored: return "ignored" }
        }
        var out = ["a key under \(fullScreenKeyGuard) s after the card appeared: ignored (every key, every card)"]
        for guardTime in [0.59, 0.6] {
            let some = ["return", "2", "3", "esc", "s", ",", "x"].map { fullScreenKeyAction($0, rows: 3, canSnooze: true, sinceShown: guardTime) }
            if guardTime < fullScreenKeyGuard { out.append("  at \(guardTime) s: " + some.map(name).joined(separator: ", ")) }
        }
        out.append("from 0.6 s:  key | 1 meeting | 2 meetings | 3 meetings | 1 meeting, no Snooze left")
        for k in ["return", "2", "3", "esc", "s", ",", "x"] {
            let cells = [(1, true), (2, true), (3, true), (1, false)].map { name(fullScreenKeyAction(k, rows: $0.0, canSnooze: $0.1, sinceShown: 0.6)) }
            out.append("  \(k) | " + cells.joined(separator: " | "))
        }
        return out
    }
}

extension ReminderPlanMode {
    /// `CalendarDesk --reminder-screens`: which screen the notice goes to (REQ-REM-42) and where it sits, on made-up screens.
    static func screenTable() -> [String] {
        // a laptop screen (primary, 1512x982) with a 1920x1080 display to its right and one above it; AppKit frames, y up
        let frames = [CGRect(x: 0, y: 0, width: 1512, height: 982), CGRect(x: 1512, y: 0, width: 1920, height: 1080), CGRect(x: 0, y: 982, width: 1920, height: 1080)]
        func win(_ x: CGFloat, _ yTop: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: yTop, width: w, height: h) }   // CoreGraphics: y from the top of the primary screen
        let cases: [(String, [CGRect])] = [
            ("front window on the laptop", [win(100, 100, 900, 600)]),
            ("front window on the right display", [win(1700, 100, 1000, 700)]),
            ("front window on the display above (y is negative from the top of the primary)", [win(200, -800, 1000, 700)]),
            ("front window across two screens: the one with more of it", [win(1200, 100, 900, 600)]),
            ("front window off every screen: the mouse decides", [win(9000, 9000, 500, 500)]),
            ("no window", []),
            ("the first window is off screen, the next is on the laptop", [win(9000, 9000, 500, 500), win(100, 100, 900, 600)])]
        var out: [String] = []
        for (name, w) in cases { out.append("\(name): " + (screenIndex(windowBounds: w, screenFrames: frames, primaryHeight: 982).map { "screen \($0 + 1)" } ?? "none (mouse)")) }
        let f = NoticeController.frame(visible: NSRect(x: 0, y: 0, width: 1512, height: 944), size: NSSize(width: 360, height: 120))
        out.append("notice on a 1512 x 944 usable area, 360 x 120: x \(Int(f.minX)) y \(Int(f.minY)) (12 pt from the right edge: \(Int(1512 - f.maxX)), 12 pt under the top: \(Int(944 - f.maxY)))")
        return out
    }
}

// MARK: - Test shim: the answer and the type of a meeting from a local ICS file
// The ICS reader does not carry the person's answer or Google's event type (the accounts work fills `Event.origin` from Google).
// So that declined meetings and focus time can be tested with an ICS file, a LOCAL file's PARTSTAT of the attendee
// `NEXTCAL_SELF` (default me@example.com) and its X-GOOGLE-EVENT-TYPE are copied onto events that carry neither yet.
// Event building fills `origin` when the fake account has an address (NEXTCAL_ICS_FILES); this shim covers the single test file.
enum ICSOriginShim {
    static func annotate(_ events: [Event]) -> [Event] {
        // only the developers' test file: never the person's own calendar source (no extra read on every poll in the app)
        guard let u = Config.envPath("NEXTCAL_ICS_FILE"), let text = try? String(contentsOf: u, encoding: .utf8) else { return events }
        let me = (ProcessInfo.processInfo.environment["NEXTCAL_SELF"] ?? "me@example.com").lowercased()
        var info: [String: (Response, String)] = [:]
        for r in parseCalendar(text) {
            guard let uid = r["UID"]?.first?.value else { continue }
            var resp = Response.none
            for a in r["ATTENDEE"] ?? [] where a.value.lowercased().replacingOccurrences(of: "mailto:", with: "") == me {
                switch (a.params["PARTSTAT"] ?? "").uppercased() {
                case "ACCEPTED": resp = .accepted
                case "TENTATIVE": resp = .tentative
                case "DECLINED": resp = .declined
                case "NEEDS-ACTION": resp = .needsAction
                default: break
                }
            }
            info[uid] = (resp, r["X-GOOGLE-EVENT-TYPE"]?.first?.value ?? "default")
        }
        return events.map { e in
            var e = e
            guard e.origin.response == .none, e.origin.eventType == "default", let i = info[e.uid] else { return e }
            e.origin.response = i.0; e.origin.eventType = i.1
            return e
        }
    }
}

extension ReminderPlanMode {
    /// `CalendarDesk --join-shortcut-table`: parse, labels, the Mac check, the lease and the key codes of the join shortcut (REQ-KEY-05, 06, 04).
    static func joinShortcutTable() -> [String] {
        var out = ["default: \(JoinShortcut.defaultStored) = \(JoinShortcut.defaultShortcut.macLabel)", "parse and label:"]
        for t in ["ctrl+alt+j", "CTRL+SHIFT+J", "meta+alt+shift+ctrl+9", "alt+meta+j", "j", "ctrl+j+k", "ctrl+", "hyper+j", "ctrl+f5", "ctrl+é", ""] {
            out.append("  \"\(t)\" -> " + (Shortcut.parse(t).map { "\($0.stored) \($0.macLabel)" } ?? "not a shortcut"))
        }
        out.append("stored value: missing/damaged -> default; \"off\" -> off")
        for v: Any? in [nil, "off", "OFF", "ctrl+shift+k", "garbage", 7] {
            out.append("  \(v.map { "\($0)" } ?? "(missing)") -> " + (JoinShortcut.fromStored(v).map { $0.stored } ?? "off"))
        }
        out.append("validate (Mac):")
        for t in ["ctrl+shift+j", "ctrl+alt+j", "alt+meta+j", "shift+meta+j", "ctrl+meta+m", "ctrl+meta+k", "ctrl+alt+shift+meta+q", "meta+j", "shift+j", "ctrl+shift+9", "ctrl+alt+shift+k"] {
            let c = JoinShortcut.validate(Shortcut.parse(t)!)
            out.append("  \(t): " + (JoinShortcut.text(c) ?? "ok"))
        }
        out.append("lease (want, shortcut -> action; state):")
        var l = ShortcutLease()
        let a = Shortcut.parse("ctrl+shift+j")!, b = Shortcut.parse("ctrl+shift+k")!
        func name(_ x: LeaseAction) -> String {
            switch x { case .none: return "none"; case .register(let s): return "register \(s.stored)"; case .release: return "release"; case .releaseThenRegister(let s): return "release, register \(s.stored)" }
        }
        func step(_ want: Bool, _ s: Shortcut?, ok: Bool? = nil) {
            let act = l.step(want: want, shortcut: s)
            if let ok = ok { l.result(ok: ok) }
            out.append("  want=\(want) \(s?.stored ?? "off") -> \(name(act)); \(l.line(shortcutOff: false))")
        }
        step(false, a); step(true, a, ok: true); step(true, a); step(true, b, ok: true); step(false, b)
        step(true, a, ok: false); step(true, a); step(true, b, ok: true); step(false, b); step(true, nil)
        out.append("key codes (ANSI positions): " + "ajkm059".map { "\($0)=\(HotKeyCodes.codes[$0]!)" }.joined(separator: " "))
        let sysEntries: [(code: UInt32, modifiers: UInt, enabled: Bool)] = [(38, UInt(controlKey | shiftKey), true), (40, UInt(controlKey | shiftKey), false)]
        out.append("system shortcut list: ctrl+shift+j enabled -> \(HotKeyCodes.systemUses(a, entries: sysEntries) ? "taken" : "free"); ctrl+shift+k disabled -> \(HotKeyCodes.systemUses(b, entries: sysEntries) ? "taken" : "free")")
        return out
    }
}
