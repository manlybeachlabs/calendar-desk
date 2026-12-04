import Foundation

// MARK: - The reminder planner (pure: no windows, no timers, no clock of its own)
// Spec docs/spec-reminders-accounts.md, REQ-REM-03 to REQ-REM-55. `ReminderEngine.evaluate` is given the time, the events, the
// settings and the situation (display asleep, microphone), and answers what is on screen at that moment: the notice rows, the menu
// bar signal, the full-screen card, a sound to play, and the next moment something changes. The engine keeps only what the rules need
// to remember (what was already shown, snoozes); what the person acted on is persisted by `ReminderStateStore` for 24 hours.
// `ReminderCenter` (windows, timers) and `--reminder-plan` (text) both drive this one engine.

/// What the person acted on, kept 24 h in `reminders-state.json`.
struct ReminderState: Equatable {
    var acted: [String: Double] = [:]        // meeting key -> when Join, Dismiss or Open Event was used
    var barStopped: [String: Double] = [:]   // meeting key -> when a click on the menu bar item stopped its signal

    mutating func prune(at t: Date) {
        let cut = t.timeIntervalSince1970 - 24 * 3600
        acted = acted.filter { $0.value > cut }; barStopped = barStopped.filter { $0.value > cut }
    }
}

enum ReminderStateStore {
    static var file: URL { Config.dir.appendingPathComponent("reminders-state.json") }
    static func load() -> ReminderState {
        guard let d = try? Data(contentsOf: file), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return ReminderState() }
        func map(_ k: String) -> [String: Double] { (o[k] as? [String: Any] ?? [:]).compactMapValues { ($0 as? NSNumber)?.doubleValue } }
        return ReminderState(acted: map("acted"), barStopped: map("barStopped"))
    }
    static func save(_ s: ReminderState) {
        let o: [String: Any] = ["acted": s.acted, "barStopped": s.barStopped]
        if let d = try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys]) { writePrivate(d, to: file) }
    }
}

/// One meeting row of the notice or the card.
struct ReminderRow: Equatable {
    var key: String
    var title: String
    var timeText: String        // "10:00 – 10:30"
    var calendar: String
    var account: String
    var colorHex: String?
    var service: String?        // "Google Meet", "Zoom"...; nil = no call link (Open Event)
    var pill: String            // "in 2 min", "now", "started 3 min ago"
    var urgent: Bool            // the pill is red ("now")
    var detail: String { [timeText, calendar, account].filter { !$0.isEmpty }.joined(separator: " · ") }
}

enum BarSignal: String { case none, glow, nowBreathing, nowSteady }

struct FullCard: Equatable {
    var rows: [ReminderRow]     // up to 3
    var more: Int               // meetings beyond the third ("+N more · open the menu")
    var canSnooze: Bool
}

/// Something that became visible (or was played) at this evaluation, with the mark that scheduled it (the log shows the delay).
struct ReminderShown {
    var kind: String            // notice, full, glow, red
    var key: String
    var title: String
    var scheduled: Date
    var why: String
}

struct ReminderEnv { var displayAsleep = false; var micInUse = false }

struct ReminderOutput {
    var notice: [ReminderRow] = []        // at most 3
    var noticeMore = 0
    var noticeKeys: [String] = []         // every key in the notice, also the ones behind "+N more" (Dismiss All)
    var signal = BarSignal.none
    var signalKeys: [String] = []
    var barTitle: String?                 // nil: the usual title
    var barSpoken: String?
    var breatheUntil: Date?               // the red capsule breathes until then, then stays steady
    var full: FullCard?
    var sound: String?
    var shown: [ReminderShown] = []
    var why: [String] = []
    var next: (date: Date, what: String)?
}

/// REQ-REM-32 key table. `key`: "return", "esc", "s", ",", "2", "3". Keys are ignored for the first 0.6 s.
enum FullScreenAction: Equatable { case join(Int), dismiss, snooze, settings, ignored }
let fullScreenKeyGuard: TimeInterval = 0.6
func fullScreenKeyAction(_ key: String, rows: Int, canSnooze: Bool, sinceShown: TimeInterval) -> FullScreenAction {
    guard sinceShown >= fullScreenKeyGuard else { return .ignored }
    switch key {
    case "return": return rows >= 1 ? .join(0) : .ignored
    case "2": return rows >= 2 ? .join(1) : .ignored
    case "3": return rows >= 3 ? .join(2) : .ignored
    case "esc": return .dismiss
    case "s": return canSnooze ? .snooze : .ignored
    case ",": return .settings
    default: return .ignored
    }
}

/// "Google Meet", "Zoom"... for the Join button.
func callServiceName(_ url: URL) -> String {
    callProvider(for: url)?.name ?? (url.host ?? "").lowercased()
}

/// The log line of a mark acted on (never the title): the coordinator measures T7 from `late`.
enum ReminderLog {
    static func hash(_ key: String) -> String {
        var h: UInt64 = 0xcbf29ce484222325
        for b in key.utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        return String(format: "%08x", UInt32(truncatingIfNeeded: h >> 16 ^ h))
    }
    static func line(kind: String, key: String, mark: Date, shown: Date) -> String {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return "reminder \(kind) \(hash(key)) mark=\(f.string(from: mark)) shown=\(f.string(from: shown)) late=\(String(format: "%.1f", shown.timeIntervalSince(mark)))s"
    }
}

final class ReminderEngine {
    static let noticeLinger: TimeInterval = 600       // the notice and the full-screen reminder close 10 min after the start (REQ-06, 37)
    static let barLinger: TimeInterval = 300          // the signal stops 5 min after the start (REQ-24)
    static let barBreathing: TimeInterval = 60        // red breathes for 60 s, then steady (REQ-22)
    static let fullScreenLate: TimeInterval = 120     // after a wake or a launch the card shows only within 2 min of the start (REQ-52)
    static let snoozeSeconds: TimeInterval = 60

    var state: ReminderState
    private(set) var stateChanged = false
    private var meetings: [String: Event] = [:]
    private var noticeSeen = Set<String>()            // keys that were in the notice: stay while the lead time is made shorter
    private var forcedNotice: [String: String] = [:]  // key -> why: microphone in use, beyond the card's three, Settings on the card: the notice shows them whatever the lead time
    private enum Decision { case full, notice }
    private var decided: [String: Decision] = [:]
    private var soundDone = Set<String>()
    private var snoozeUntil: [String: Date] = [:]
    private var snoozeUsed = Set<String>()
    private var shownGlow = Set<String>(), shownRed = Set<String>(), shownFull = Set<String>()
    private var prevNotice: [String: String] = [:], prevFull: [String: String] = [:]
    private var lastSignalKeys: [String] = []
    private var wasHeld = false                       // the display was asleep or the screen locked at the last look
    private(set) var fullShownAt: Date?               // when the card appeared (the 0.6 s key guard)
    private(set) var lastOutput = ReminderOutput()

    init(state: ReminderState = ReminderState()) { self.state = state }

    func event(_ key: String) -> Event? { meetings[key] }
    func takeStateChanged() -> Bool { defer { stateChanged = false }; return stateChanged }

    // MARK: Evaluate

    func evaluate(now t: Date, events: [Event], settings: ReminderSettings, env: ReminderEnv) -> ReminderOutput {
        var out = ReminderOutput()
        state.prune(at: t)
        // meetings: remindable, deduplicated by key, in a day's reach
        var byKey: [String: Event] = [:]
        for e in events where e.remindable && e.start < t.addingTimeInterval(86400) { byKey[e.meetingKey] = e }
        meetings = byKey
        let keys = Set(byKey.keys)
        noticeSeen.formIntersection(keys); forcedNotice = forcedNotice.filter { keys.contains($0.key) }; decided = decided.filter { keys.contains($0.key) }
        snoozeUntil = snoozeUntil.filter { keys.contains($0.key) }; snoozeUsed.formIntersection(keys)
        shownGlow.formIntersection(keys); shownRed.formIntersection(keys); shownFull.formIntersection(keys); soundDone.formIntersection(keys)

        let sorted = byKey.values.sorted { ($0.start, $0.title) < ($1.start, $1.title) }
        func endOf(_ e: Event) -> Date { e.end > e.start ? e.end : e.start.addingTimeInterval(ReminderEngine.noticeLinger) }
        func over(_ e: Event) -> Bool { t >= min(e.start.addingTimeInterval(ReminderEngine.noticeLinger), endOf(e)) }
        let live = sorted.filter { state.acted[$0.meetingKey] == nil && !over($0) }

        // --- after a wake or an unlock the 2-minute rule applies again to a card that was up or due (REQ-REM-52, 54)
        if wasHeld && !env.displayAsleep {
            for e in live where decided[e.meetingKey] == .full && t.timeIntervalSince(e.start) >= ReminderEngine.fullScreenLate {
                decided[e.meetingKey] = .notice; forcedNotice[e.meetingKey] = "after wake or unlock, started over 2 min ago"
                out.why.append("no full screen for \(e.title) after wake or unlock: started \(Int(t.timeIntervalSince(e.start) / 60)) min ago (over 2)")
            }
        }
        wasHeld = env.displayAsleep
        // --- full-screen decision, once per meeting, at the first look at or after the start (REQ-REM-30, 52, 55)
        for e in live where e.start <= t && decided[e.meetingKey] == nil {
            let k = e.meetingKey
            if !settings.coverScreen { decided[k] = .notice; continue }
            if env.displayAsleep { continue }   // held until wake or unlock
            if t.timeIntervalSince(e.start) >= ReminderEngine.fullScreenLate { decided[k] = .notice; out.why.append("no full screen for \(e.title): started \(Int(t.timeIntervalSince(e.start) / 60)) min ago (over 2)"); continue }
            if settings.notWhileMicInUse && env.micInUse { decided[k] = .notice; forcedNotice[k] = "microphone in use"; out.why.append("microphone in use: notice instead of full screen for \(e.title)"); continue }
            decided[k] = .full
        }
        // --- full-screen card: up to 3, the rest go to the notice
        var fullLive = live.filter { decided[$0.meetingKey] == .full && (snoozeUntil[$0.meetingKey] ?? .distantPast) <= t }
        if env.displayAsleep { fullLive = [] }
        if !settings.coverScreen { fullLive = [] }
        if fullLive.count > 3 {
            for e in fullLive.dropFirst(3) { decided[e.meetingKey] = .notice; forcedNotice[e.meetingKey] = "beyond the card's three" }
        }
        let cardEvents = Array(fullLive.prefix(3))
        // the ones beyond the three wait in the notice while the card is up: the card keeps counting them at every look, but only those
        // of its own minutes (the same alert, REQ-REM-33)
        func minute(_ d: Date) -> Int { Int((d.timeIntervalSince1970 / 60).rounded(.down)) }
        let cardMinutes = Set(cardEvents.map { minute($0.start) })
        let beyond = live.filter { cardMinutes.contains(minute($0.start)) && forcedNotice[$0.meetingKey] == "beyond the card's three" && (snoozeUntil[$0.meetingKey] ?? .distantPast) <= t }.count
        if !cardEvents.isEmpty {
            let rows = cardEvents.map { row($0, at: t) }
            out.full = FullCard(rows: rows, more: beyond, canSnooze: cardEvents.allSatisfy { !snoozeUsed.contains($0.meetingKey) })
            if fullShownAt == nil || Set(prevFull.keys).isDisjoint(with: cardEvents.map { $0.meetingKey }) { fullShownAt = t }   // a new card (another minute): the key guard starts again
        } else { fullShownAt = nil }
        let cardKeys = Set(cardEvents.map { $0.meetingKey })
        for e in cardEvents where shownFull.insert(e.meetingKey).inserted {
            out.shown.append(ReminderShown(kind: "full", key: e.meetingKey, title: e.title, scheduled: max(e.start, snoozeUntil[e.meetingKey] ?? e.start),
                                           why: snoozeUsed.contains(e.meetingKey) ? "snooze ended" : (t.timeIntervalSince(e.start) < 1.5 ? "minute 0" : "after wake or launch, started \(Int(t.timeIntervalSince(e.start))) s ago")))
        }

        // --- notice
        var rowsAll: [Event] = []
        for e in live {
            let k = e.meetingKey
            let inLead = settings.leadMinutes.map { t >= e.start.addingTimeInterval(-Double($0) * 60) } ?? false
            let stays = settings.leadMinutes != nil && noticeSeen.contains(k)
            guard inLead || stays || forcedNotice[k] != nil else { continue }
            if cardKeys.contains(k) { continue }
            if (snoozeUntil[k] ?? .distantPast) > t { continue }
            rowsAll.append(e)
        }
        if env.displayAsleep || out.full != nil { rowsAll = [] }   // held (REQ-54), or the card is up (one reminder at a time, REQ-35)
        out.noticeKeys = rowsAll.map { $0.meetingKey }
        out.notice = rowsAll.prefix(3).map { row($0, at: t) }
        out.noticeMore = max(0, rowsAll.count - 3)
        var newlyShown: [Event] = []
        for e in rowsAll where !noticeSeen.contains(e.meetingKey) { noticeSeen.insert(e.meetingKey); newlyShown.append(e) }
        for e in newlyShown {
            let lead = settings.leadMinutes
            let sched = lead.map { e.start.addingTimeInterval(-Double($0) * 60) } ?? e.start
            let late = t.timeIntervalSince(sched)
            let why = forcedNotice[e.meetingKey] ?? (late < 1.5 ? "lead mark" : (e.start <= t ? "after wake or launch, started \(Int(t.timeIntervalSince(e.start) / 60)) min ago" : "after wake or launch, lead mark passed"))
            out.shown.append(ReminderShown(kind: "notice", key: e.meetingKey, title: e.title, scheduled: forcedNotice[e.meetingKey] != nil ? e.start : sched, why: why))
        }
        if let s = settings.soundName {
            let fresh = newlyShown.filter { soundDone.insert($0.meetingKey).inserted }
            if !fresh.isEmpty { out.sound = s }
        }

        // --- menu bar signal (REQ-REM-20 to 28)
        if settings.animateBar {
            var glow: [Event] = [], red: [Event] = []
            // a snoozed meeting is quiet everywhere until its card comes back (one action, every surface)
            for e in live where state.barStopped[e.meetingKey] == nil && (snoozeUntil[e.meetingKey] ?? .distantPast) <= t {
                if t >= e.start.addingTimeInterval(-60) && t < e.start { glow.append(e) }
                else if t >= e.start && t < e.start.addingTimeInterval(ReminderEngine.barLinger) { red.append(e) }
            }
            let group = red.isEmpty ? glow : red
            if let first = group.first {
                out.signalKeys = group.map { $0.meetingKey }
                let breathing = red.contains { t < $0.start.addingTimeInterval(ReminderEngine.barBreathing) }
                out.signal = red.isEmpty ? .glow : (breathing ? .nowBreathing : .nowSteady)
                out.breatheUntil = breathing ? red.map { $0.start.addingTimeInterval(ReminderEngine.barBreathing) }.max() : nil
                let plus = group.count > 1 ? " +\(group.count - 1)" : ""
                out.barTitle = fitBarText(prefix: "", title: first.title, suffix: plus + (red.isEmpty ? " in 1m" : " · now"))
                out.barSpoken = "Calendar Desk. " + first.title + (group.count > 1 ? " and \(group.count - 1) more, " : ", ") + (red.isEmpty ? "starting in 1 minute" : "starting now")
                for e in glow where red.isEmpty && shownGlow.insert(e.meetingKey).inserted {
                    out.shown.append(ReminderShown(kind: "glow", key: e.meetingKey, title: e.title, scheduled: e.start.addingTimeInterval(-60), why: "minute 1"))
                }
                for e in red where shownRed.insert(e.meetingKey).inserted {
                    out.shown.append(ReminderShown(kind: "red", key: e.meetingKey, title: e.title, scheduled: e.start, why: "minute 0"))
                }
            }
        }
        lastSignalKeys = out.signalKeys

        // --- reasons: what appeared and what went away since the last look
        for s in out.shown { out.why.append("\(s.kind) shown: \(s.title) (\(s.why))") }
        let nowNotice = Dictionary(out.noticeKeys.compactMap { k in byKey[k].map { (k, $0.title) } }, uniquingKeysWith: { a, _ in a })
        for (k, title) in prevNotice.sorted(by: { ($0.value, $0.key) < ($1.value, $1.key) }) where nowNotice[k] == nil {
            out.why.append("notice row closed: \(title) (\(closeReason(k, title: title, byKey: byKey, t: t, settings: settings, full: cardKeys, env: env)))")
        }
        let nowFull = Dictionary(cardEvents.map { ($0.meetingKey, $0.title) }, uniquingKeysWith: { a, _ in a })
        for (k, title) in prevFull.sorted(by: { ($0.value, $0.key) < ($1.value, $1.key) }) where nowFull[k] == nil {
            out.why.append("full screen closed: \(title) (\(closeReason(k, title: title, byKey: byKey, t: t, settings: settings, full: cardKeys, env: env)))")
        }
        prevNotice = nowNotice; prevFull = nowFull

        out.next = nextMark(after: t, live: live, settings: settings)
        lastOutput = out
        return out
    }

    private func closeReason(_ k: String, title: String, byKey: [String: Event], t: Date, settings: ReminderSettings, full: Set<String>, env: ReminderEnv) -> String {
        guard let e = byKey[k] else { return "gone from the calendar: cancelled, moved, declined or unticked" }
        if state.acted[k] != nil { return "acted on" }
        if t >= e.start.addingTimeInterval(ReminderEngine.noticeLinger) || (t >= e.end && e.end > e.start) { return "10 minutes after the start" }
        if !full.isEmpty { return "full screen shows" }
        if (snoozeUntil[k] ?? .distantPast) > t { return "snoozed" }
        if env.displayAsleep { return "display asleep: held" }
        if settings.leadMinutes == nil && forcedNotice[k] == nil { return "Remind me is Off" }
        if let f = forcedNotice[k] { return "moved to the notice: \(f)" }
        return "other"
    }

    private func row(_ e: Event, at t: Date) -> ReminderRow {
        let delta = e.start.timeIntervalSince(t)
        var pill: String, urgent = false
        if delta > 0 { pill = "in \(Int(ceil(delta / 60))) min" }
        else if -delta < 60 { pill = "now"; urgent = true }
        else { pill = "started \(Int(-delta / 60)) min ago" }
        let time = "\(menuTime(e.start)) – \(menuTime(e.end))"
        return ReminderRow(key: e.meetingKey, title: e.title, timeText: time, calendar: e.calendarName, account: e.account, colorHex: e.origin.calendarColor,
                           service: accountJoinURL(e).map(callServiceName), pill: pill, urgent: urgent)
    }

    // MARK: Next mark and extra reads

    /// The moments something can change: lead time, minute 1, the start, every minute while a notice may be open, +5 and +10 minutes,
    /// the end of a snooze, and the two extra reads (60 s before the lead mark; 45 s before the start when the signal or full screen is on).
    func marks(live: [Event], settings: ReminderSettings) -> [(Date, String)] {
        var m: [(Date, String)] = []
        for e in live {
            let s = e.start, k = e.meetingKey
            if let lead = settings.leadMinutes {
                let l = s.addingTimeInterval(-Double(lead) * 60)
                m.append((l, "lead")); m.append((l.addingTimeInterval(-60), "read"))
                var c = l.addingTimeInterval(60)
                while c < s { m.append((c, "countdown")); c = c.addingTimeInterval(60) }
            }
            if settings.animateBar { m.append((s.addingTimeInterval(-60), "minute 1")) }
            m.append((s, "start"))
            if settings.animateBar || settings.coverScreen { m.append((s.addingTimeInterval(-45), "read")) }
            for j in 1...10 { m.append((s.addingTimeInterval(Double(j) * 60), j == 1 ? "started 1 min" : "countdown")) }
            if settings.animateBar { m.append((s.addingTimeInterval(ReminderEngine.barLinger), "bar stops")) }
            m.append((s.addingTimeInterval(ReminderEngine.noticeLinger), "close"))
            if e.end > e.start && e.end < s.addingTimeInterval(ReminderEngine.noticeLinger) { m.append((e.end, "close")) }
            if let u = snoozeUntil[k] { m.append((u, "snooze ends")) }
        }
        return m
    }

    private func nextMark(after t: Date, live: [Event], settings: ReminderSettings) -> (Date, String)? {
        marks(live: live, settings: settings).filter { $0.0 > t }.min { $0.0 < $1.0 }.map { ($0.0, $0.1) }
    }

    /// Times of the extra reads (REQ-REM-12) of the meetings not yet acted on, for the centre to ask the refresh gate.
    func readTimes(settings: ReminderSettings) -> [Date] {
        let live = meetings.values.filter { state.acted[$0.meetingKey] == nil }
        return marks(live: Array(live), settings: settings).filter { $0.1 == "read" }.map { $0.0 }.sorted()
    }

    // MARK: Actions (the person clicked or pressed a key)

    private func markActed(_ keys: [String], at t: Date) {
        for k in keys { state.acted[k] = t.timeIntervalSince1970 }
        if !keys.isEmpty { stateChanged = true }
    }
    /// Join or Open Event in the notice, Dismiss on a row, Dismiss All, Dismiss on the card: every reminder for the meeting ends.
    func acted(_ keys: [String], at t: Date) { markActed(keys, at: t) }
    /// Meetings that start in the same minute are one alert: the card's meetings and every other meeting of the same minute (also the
    /// ones beyond the card's three, which wait in the notice). The card's Dismiss, Join and Snooze apply to all of them, on every surface.
    func alertKeys(_ cardKeys: [String]) -> [String] {
        func minute(_ d: Date) -> Int { Int((d.timeIntervalSince1970 / 60).rounded(.down)) }
        let minutes = Set(cardKeys.compactMap { meetings[$0].map { minute($0.start) } })
        let same = meetings.values.filter { minutes.contains(minute($0.start)) && state.acted[$0.meetingKey] == nil }
            .sorted { ($0.start, $0.title) < ($1.start, $1.title) }.map { $0.meetingKey }
        return cardKeys + same.filter { !cardKeys.contains($0) }
    }
    /// Dismiss (All) on the card: every meeting of the alert ends everywhere (card, notice, menu bar), also after a relaunch.
    func dismissCard(_ cardKeys: [String], at t: Date) { markActed(alertKeys(cardKeys), at: t) }
    /// Join on the card: the clicked meeting opens and the whole alert ends everywhere (the other meetings of that minute too).
    func joinedFromCard(_ key: String, cardKeys: [String], at t: Date) { markActed(alertKeys(cardKeys), at: t) }
    /// REQ-KEY-03: the join shortcut ends the whole alert like Join on the card: the card's meetings (or, without a card, the meeting and every
    /// other meeting of its minute) end everywhere.
    func joinedByShortcut(_ key: String, cardKeys: [String], at t: Date) { markActed(alertKeys(cardKeys.isEmpty ? [key] : cardKeys), at: t) }
    /// Settings or a link on the card: the card closes and its meetings are in the corner notice (not acted on: Join is still there).
    func fullToNotice(_ keys: [String]) {
        // the person's own click, not a new reminder: no sound and no "shown" log line (whose `late` would be their reaction time)
        for k in keys { decided[k] = .notice; forcedNotice[k] = "Settings or a link on the full screen"; noticeSeen.insert(k); soundDone.insert(k) }
    }
    /// Snooze: the card closes and comes back once, 60 s later, without Snooze.
    func snooze(_ keys: [String], at t: Date) {
        for k in alertKeys(keys) { snoozeUntil[k] = t.addingTimeInterval(ReminderEngine.snoozeSeconds); snoozeUsed.insert(k); shownFull.remove(k) }
    }
    /// What another copy of the app acted on (it wrote the same state file): merged in, so its Dismiss, Join or bar click applies here too.
    func merge(_ other: ReminderState) {
        for (k, v) in other.acted where state.acted[k] == nil { state.acted[k] = v }
        for (k, v) in other.barStopped where state.barStopped[k] == nil { state.barStopped[k] = v }
    }
    /// A click on the menu bar item: the signal stops for the signalled meetings, for good (also the red of minute 0).
    func clickedBar(at t: Date) {
        for k in lastSignalKeys { state.barStopped[k] = t.timeIntervalSince1970 }
        if !lastSignalKeys.isEmpty { stateChanged = true }
        lastSignalKeys = []
    }
}

/// Join (or Open Event, without a call link) of a meeting, with the meeting's account (REQ-REM-04); the existing routing does the rest.
func reminderOpen(_ e: Event, join: Bool) {
    if join, let u = accountJoinURL(e) { openJoinURL(u) } else { openInCalendarApp(accountPageURL(e) ?? weekViewURL(eid: nil, start: e.start)) }
}
