import Foundation

/// `CalendarDesk --offline-rules-test`: prints what the pure rules of the offline menu decide (no network, no files).
enum OfflineRules {
    static func table() -> [String] {
        var out: [String] = []
        out.append("retry schedule after 1, 2, 3, 4, 5 offline reads in a row: " + (1...5).map { "\(Int(OfflineBackoff.delay(offlineReads: $0))) s" }.joined(separator: ", "))

        // MenuData: due times while offline, and the start over after a good read
        var d = MenuData()
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let failed = LoadResult(events: nil, source: nil, errors: ["x"], problem: "Can't reach your private address.", offline: true)
        var t = t0
        var waits: [Int] = []
        _ = d.apply(LoadResult(events: [], source: "ics", errors: []), at: t)
        out.append("good read: offline \(d.offline), due \(d.retryDue(at: t.addingTimeInterval(600)))")
        for _ in 0..<4 {
            _ = d.apply(failed, at: t)
            let wait = (1...120).first { d.retryDue(at: t.addingTimeInterval(Double($0))) } ?? -1
            waits.append(wait); t = t.addingTimeInterval(Double(wait))
        }
        out.append("waits between offline reads: " + waits.map(String.init).joined(separator: ", "))
        _ = d.apply(LoadResult(events: [], source: "ics", errors: []), at: t)
        _ = d.apply(failed, at: t)
        out.append("first wait after a good read: \((1...120).first { d.retryDue(at: t.addingTimeInterval(Double($0))) } ?? -1)")

        // no provider at all: the list and the file go (the C# core does the same)
        var m = MenuData(); _ = m.apply(LoadResult(events: [], source: "ics", errors: []), at: t)
        let none = m.apply(LoadResult(events: nil, source: nil, errors: [], problem: Plain.liveOff), at: t)
        out.append("no provider at all: \(none); a failing address: " + "\(m.apply(failed, at: t))")

        // one read at a time
        var slot = ReadSlot()
        slot.begin(); slot.skipped(.manual); slot.skipped(.timer)
        out.append("manual and timer while reading: running \(slot.running), read again after: \(slot.finish())")
        slot.begin(); slot.skipped(.setup)
        out.append("tick change while reading: read again after: \(slot.finish()); then: \(slot.finish())")
        slot.begin(); slot.skipped(.offlineRetry)
        out.append("offline retry or network back while reading: read again after: \(slot.finish()); then: \(slot.finish())")
        var gate = RefreshGate()
        _ = gate.allow(.start, at: t)
        out.append("a skipped Refresh Now leaves the gate alone: first click after 61 s allowed: \(gate.allow(.manual, at: t.addingTimeInterval(61)))")

        // network error codes
        func cf(_ c: Int) -> Bool { isNetworkFailure(NSError(domain: "kCFErrorDomainCFNetwork", code: c)) }
        out.append("CFNetwork codes read as no network: " + [1, 2, 300, 302, 305, 306, 307, 308, 309, 310, 311].filter(cf).map(String.init).joined(separator: ", "))
        out.append("offline errors: " + [NSURLErrorNotConnectedToInternet, NSURLErrorTimedOut].map { isNetworkFailure(NSError(domain: NSURLErrorDomain, code: $0)) ? "yes" : "no" }.joined(separator: ", ")
                   + "; LiveError offline: \(isNetworkFailure(LiveError(kind: .offline))); LiveError http: \(isNetworkFailure(LiveError(kind: .http, status: 500)))")

        // the account search: no network past index 0 fails the read
        var failedRead = "no"
        do { _ = try discoverAccounts { i in
            if i == 0 { return AccountAnswer(status: 200, address: "a@example.com") }
            throw LiveError(kind: .offline, detail: "fake")
        } } catch { failedRead = isNetworkFailure(error) ? "the whole read fails as offline" : "other" }
        out.append("account search, network gone at the second account: " + failedRead)

        // seeding the registry from the saved meetings
        func ev(_ account: String, _ cal: String, _ color: String) -> Event {
            Event(uid: account + cal, title: "T", start: t, end: t.addingTimeInterval(3600), allDay: false, joinURL: nil, location: "", source: "x", pageURL: nil, links: [],
                  origin: EventOrigin(calendarID: cal, calendarName: cal, calendarColor: color, account: account))
        }
        let reg = CalendarRegistry()
        reg.seed(from: [ev("b@example.org", "Work", "#111111"), ev("a@example.com", "Home", "#222222"), ev("a@example.com", "Home", "#222222")], order: ["a@example.com", "b@example.org"])
        out.append("seeded accounts: " + reg.accounts.map { "\($0.address) [\($0.calendars.map { "\($0.id) \($0.color ?? "-")" }.joined(separator: ", "))]" }.joined(separator: "; "))
        out.append("seeded from nothing but is not a fresh list (the next read still discovers): " + (reg.cachedLive(at: t) == nil ? "yes" : "no"))
        reg.seed(from: [ev("c@example.com", "X", "#333333")], order: [])
        out.append("seeding again changes nothing: " + reg.accounts.map { $0.address }.joined(separator: ", "))
        return out
    }
}
