import Foundation

// Several calendars and accounts (spec docs/spec-reminders-accounts.md, REQ-ACC-*).
// Calendar Desk only reads. The ticks are local (calendars.json); nothing is ever written to Google (REQ-ACC-06).

// MARK: - Model

struct CalendarInfo: Equatable {
    var id: String
    var name: String
    var color: String?          // "#rrggbb"
    var googleSelected: Bool    // Google's own tick (`selected`); fake calendars count as selected
}

struct AccountInfo: Equatable {
    var address: String         // accounts are keyed by address, never by index (REQ-ACC-01)
    var calendars: [CalendarInfo]
}

enum CalendarRules {
    /// REQ-ACC-04: holidays and birthdays start unticked (the id ENDS with these, e.g. `en.vietnamese#holiday@group.v.calendar.google.com`).
    static func startsUnticked(_ id: String) -> Bool {
        id.hasSuffix("#holiday@group.v.calendar.google.com") || id.hasSuffix("#contacts@group.v.calendar.google.com")
    }
    static func firstTick(id: String, googleSelected: Bool) -> Bool { googleSelected && !startsUnticked(id) }
    static let keepDays = 30.0   // REQ-ACC-11
}

/// "a@example.com" -> "a". When two shown accounts share the short name, both show the full address (REQ-ACC-07).
func accountLabels(_ addresses: [String]) -> [String: String] {
    func short(_ a: String) -> String { a.split(separator: "@", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? a }
    var count: [String: Int] = [:]
    for a in addresses { count[short(a), default: 0] += 1 }
    var out: [String: String] = [:]
    for a in addresses { out[a] = (count[short(a)] ?? 0) > 1 ? a : short(a) }
    return out
}

func colorFromHex(_ s: String?) -> (r: Double, g: Double, b: Double)? {
    guard var h = s?.trimmingCharacters(in: .whitespaces), !h.isEmpty else { return nil }
    if h.hasPrefix("#") { h.removeFirst() }
    guard h.count == 6, let v = Int(h, radix: 16) else { return nil }
    return (Double((v >> 16) & 255) / 255, Double((v >> 8) & 255) / 255, Double(v & 255) / 255)
}

// MARK: - Ticks (calendars.json)

/// The person's choices: ticked or not, per account address and calendar id. A signed-out account keeps its ticks for 30 days.
final class CalendarChoices {
    static let shared = CalendarChoices()
    private let lock = NSLock()
    private var accounts: [String: (lastSeen: TimeInterval, ticks: [String: Bool])] = [:]

    private var file: URL { Config.dir.appendingPathComponent("calendars.json") }
    init() { load() }

    private func load() {
        guard let d = try? Data(contentsOf: file), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let accs = j["accounts"] as? [String: Any] else { return }   // missing or damaged: nothing chosen yet (first-seen defaults)
        for (addr, v) in accs {
            guard let o = v as? [String: Any] else { continue }
            let cals = (o["calendars"] as? [String: Any]) ?? [:]
            var ticks: [String: Bool] = [:]
            for (id, t) in cals { if let b = t as? Bool { ticks[id] = b } }
            accounts[addr] = ((o["lastSeen"] as? Double) ?? 0, ticks)
        }
    }

    private func save() {   // caller holds the lock
        var accs: [String: Any] = [:]
        for (a, v) in accounts { accs[a] = ["lastSeen": v.lastSeen, "calendars": v.ticks] }
        guard let data = try? JSONSerialization.data(withJSONObject: ["version": 1, "accounts": accs], options: [.sortedKeys, .prettyPrinted]) else { return }
        writePrivate(data, to: file)
    }

    /// A calendar not seen yet counts by its first-seen rule (Google's tick is not known here: only holidays and birthdays start off).
    func isTicked(_ account: String, _ id: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return accounts[account]?.ticks[id] ?? !CalendarRules.startsUnticked(id)
    }

    func setTicked(_ account: String, _ id: String, _ on: Bool) {
        lock.lock(); defer { lock.unlock() }
        var a = accounts[account] ?? (lastSeen: now().timeIntervalSince1970, ticks: [:])
        a.ticks[id] = on
        accounts[account] = a
        save()
    }

    /// The accounts of the latest read: first-seen calendars get their default (REQ-ACC-04), later changes of Google's tick do not
    /// override; accounts that are gone keep their ticks for 30 days (REQ-ACC-11).
    func register(_ list: [AccountInfo], at t: Date) {
        lock.lock(); defer { lock.unlock() }
        var changed = false
        for acc in list where !acc.address.isEmpty {
            var a = accounts[acc.address] ?? (lastSeen: 0, ticks: [:])
            for c in acc.calendars where a.ticks[c.id] == nil { a.ticks[c.id] = CalendarRules.firstTick(id: c.id, googleSelected: c.googleSelected); changed = true }
            if a.lastSeen != t.timeIntervalSince1970 { a.lastSeen = t.timeIntervalSince1970; changed = true }
            accounts[acc.address] = a
        }
        let present = Set(list.map { $0.address })
        for (addr, v) in accounts where !present.contains(addr) && t.timeIntervalSince1970 - v.lastSeen > CalendarRules.keepDays * 86400 {
            accounts[addr] = nil; changed = true
        }
        if changed { save() }
    }

    /// Accounts with ticks kept but not signed in now: address and whole days left (tests and `--calendar-choices`).
    func keptAccounts(excluding present: [String], at t: Date) -> [(address: String, daysLeft: Int)] {
        lock.lock(); defer { lock.unlock() }
        return accounts.filter { !present.contains($0.key) }.map {
            (address: $0.key, daysLeft: max(0, Int(ceil(CalendarRules.keepDays - (t.timeIntervalSince1970 - $0.value.lastSeen) / 86400))))
        }.sorted { $0.address < $1.address }
    }
}

// MARK: - Fake accounts for tests (REQ-ACC-12)

/// `NEXTCAL_ICS_FILES="path|Calendar|address|#rrggbb[|id];..."`: each file is one calendar of the account with that address.
/// `id` is optional (default: the calendar name); give a real-looking one to test holidays (`en.vietnamese#holiday@group.v.calendar.google.com`).
struct FakeCalendar { var path: String; var name: String; var address: String; var color: String?; var id: String }

enum FakeAccounts {
    static func parse(_ s: String) -> [FakeCalendar] {
        s.split(separator: ";").compactMap { part in
            let f = part.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard f.count >= 3, !f[0].isEmpty, !f[2].isEmpty else { return nil }
            let name = f[1].isEmpty ? (f[0] as NSString).lastPathComponent : f[1]
            let color = f.count > 3 && !f[3].isEmpty ? f[3] : nil
            let id = f.count > 4 && !f[4].isEmpty ? f[4] : name
            return FakeCalendar(path: (f[0] as NSString).expandingTildeInPath, name: name, address: f[2], color: color, id: id)
        }
    }
    static var calendars: [FakeCalendar]? {
        guard let s = ProcessInfo.processInfo.environment["NEXTCAL_ICS_FILES"], !s.isEmpty else { return nil }
        return parse(s)
    }
    static func accounts(_ cals: [FakeCalendar]) -> [AccountInfo] {
        var out: [AccountInfo] = []
        for c in cals {
            let info = CalendarInfo(id: c.id, name: c.name, color: c.color, googleSelected: true)
            if let i = out.firstIndex(where: { $0.address == c.address }) { out[i].calendars.append(info) } else { out.append(AccountInfo(address: c.address, calendars: [info])) }
        }
        return out
    }
}

struct FakeICSFilesProvider: EventProvider {
    let name = "ics-files"
    let calendars: [FakeCalendar]
    func fetch(from: Date, to: Date) throws -> [Event] {
        CalendarRegistry.shared.setAccounts(FakeAccounts.accounts(calendars), indexes: [:])
        var out: [Event] = []
        for c in calendars where CalendarChoices.shared.isTicked(c.address, c.id) {   // an unticked calendar is not read (REQ-ACC-05)
            let text = try String(contentsOfFile: c.path, encoding: .utf8)
            guard text.contains("BEGIN:VCALENDAR") else { throw NSError(domain: "ics", code: 2, userInfo: [NSLocalizedDescriptionKey: "not a calendar file"]) }
            out += buildEvents(parseCalendar(text), from: from, to: to, source: name,
                               origin: EventOrigin(calendarID: c.id, calendarName: c.name, calendarColor: c.color, account: c.address))
        }
        return out
    }
}

// MARK: - Discovery of the signed-in accounts (REQ-ACC-01)

struct AccountAnswer { var status: Int; var address: String? }

struct Discovery {
    var accounts: [(index: Int, address: String)]
    var stoppedAt: Int?          // the index that ended the search (nil: all six were found)
    var reason: String
}

/// Pure: indexes 0 to 5. Index 0 is always an account (even without a known address: then it is the only one). From index 1 on, the
/// first answer that is not 200, has no address, or repeats an address ends the search. Accounts are keyed by address.
func discoverAccounts(maxIndex: Int = 6, ask: (Int) throws -> AccountAnswer) rethrows -> Discovery {
    var found: [(index: Int, address: String)] = []
    var seen = Set<String>()
    for i in 0..<maxIndex {
        let a = try ask(i)
        if i == 0 {
            let addr = (a.address ?? "")
            found.append((0, addr)); seen.insert(addr.lowercased())
            if addr.isEmpty { return Discovery(accounts: found, stoppedAt: 1, reason: "no address for index 0: one account") }
            continue
        }
        guard a.status == 200 else { return Discovery(accounts: found, stoppedAt: i, reason: "index \(i) answered \(a.status)") }
        guard let addr = a.address, !addr.isEmpty else { return Discovery(accounts: found, stoppedAt: i, reason: "index \(i) has no address") }
        guard seen.insert(addr.lowercased()).inserted else { return Discovery(accounts: found, stoppedAt: i, reason: "index \(i) repeats an address") }
        found.append((i, addr))
    }
    return Discovery(accounts: found, stoppedAt: nil, reason: "all \(maxIndex) indexes answered")
}

/// Tests: `NEXTCAL_FAKE_ACCOUNTS="200:a@example.com,200:b@example.org,401"` gives the answer of each index (no network). Past the end: 401.
func fakeAccountAnswers(_ spec: String) -> [AccountAnswer] {
    spec.split(separator: ",").map { part in
        let f = part.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        return AccountAnswer(status: Int(f.first ?? "") ?? 401, address: f.count > 1 ? f[1] : nil)
    }
}

// MARK: - What the app knows right now

final class CalendarRegistry {
    static let shared = CalendarRegistry()
    private let lock = NSLock()
    private var live: [AccountInfo] = []
    private var indexes: [String: Int] = [:]
    private var listReadAt: Date?
    private var forced = false
    private var registeredFake = false
    static let listMaxAge: TimeInterval = 30 * 60   // REQ-ACC-02

    /// The accounts in Settings order (index order for live, order of appearance for fake ones).
    var accounts: [AccountInfo] {
        if let fake = FakeAccounts.calendars {
            lock.lock(); let done = registeredFake; registeredFake = true; lock.unlock()
            let a = FakeAccounts.accounts(fake)
            if !done { CalendarChoices.shared.register(a, at: now()) }
            return a
        }
        lock.lock(); defer { lock.unlock() }
        return live
    }

    func setAccounts(_ list: [AccountInfo], indexes idx: [String: Int]) {
        lock.lock()
        if FakeAccounts.calendars == nil { live = list; indexes = idx; listReadAt = now(); forced = false } else { registeredFake = true }
        lock.unlock()
        CalendarChoices.shared.register(list, at: now())
    }

    /// After a restart with no network: the accounts and calendars the saved meetings came from, so the rows keep their account dots and short
    /// labels. Only when nothing is known yet. It is not a read (`listReadAt` stays empty, so the next read still finds the accounts) and it
    /// registers no ticks. `order`: the addresses in the order of the read that was saved.
    func seed(from events: [Event], order: [String]) {
        lock.lock(); defer { lock.unlock() }
        guard FakeAccounts.calendars == nil, live.isEmpty else { return }
        var calendars: [String: [CalendarInfo]] = [:]
        for e in events where !e.origin.account.isEmpty {
            let o = e.origin
            if !(calendars[o.account] ?? []).contains(where: { $0.id == o.calendarID }) {
                calendars[o.account, default: []].append(CalendarInfo(id: o.calendarID, name: o.calendarName, color: o.calendarColor, googleSelected: true))
            }
        }
        let rank = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        live = calendars.keys.sorted { (rank[$0] ?? Int.max, $0) < (rank[$1] ?? Int.max, $1) }.map { AccountInfo(address: $0, calendars: calendars[$0]!) }
    }

    /// Settings opened or regained focus (REQ-ACC-02): the next poll reads the lists again.
    func askListRead() { lock.lock(); forced = true; lock.unlock() }
    func invalidate() { lock.lock(); listReadAt = nil; lock.unlock() }
    func cachedLive(at t: Date) -> [(info: AccountInfo, index: Int)]? {
        lock.lock(); defer { lock.unlock() }
        guard !forced, let at = listReadAt, t.timeIntervalSince(at) < CalendarRegistry.listMaxAge, !live.isEmpty else { return nil }
        return live.map { ($0, indexes[$0.address] ?? 0) }
    }

    var accountCount: Int { accounts.filter { !$0.address.isEmpty }.count }
    /// Accounts that have at least one ticked calendar.
    var tickedAccounts: [AccountInfo] {
        accounts.filter { a in a.calendars.contains { CalendarChoices.shared.isTicked(a.address, $0.id) } }
    }
    func order(of account: String) -> Int { accounts.firstIndex { $0.address == account } ?? Int.max }
}
