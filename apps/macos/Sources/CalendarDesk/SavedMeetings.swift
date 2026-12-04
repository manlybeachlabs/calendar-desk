import Foundation

// MARK: - The last good list, kept on this Mac so the menu and the reminders work offline
// One file in the settings folder (`saved-meetings.json`, mode 600): the last list a read brought, per account, before the calendar
// choices are applied (so a tick change still works on it). It holds meetings only: never the private calendar address, a cookie or a key.
// Every good read replaces the whole file; signing out of Google deletes it.

enum SavedMeetings {
    static var file: URL { Config.dir.appendingPathComponent("saved-meetings.json") }
    static let version = 1

    struct Loaded { var raw: [Event]; var savedAt: Date; var source: String?; var accountOrder: [String] = [] }

    private struct LinkDTO: Codable { var title: String; var url: String; var symbol: String }
    private struct OriginDTO: Codable {
        var calendarID: String, calendarName: String, calendarColor: String?, account: String
        var response: String, organizerIsSelf: Bool, eventType: String
    }
    private struct EventDTO: Codable {
        var uid: String, title: String, start: Date, end: Date, allDay: Bool
        var joinURL: String?, location: String, source: String, pageURL: String?
        var links: [LinkDTO], origin: OriginDTO
    }
    private struct FileDTO: Codable {
        var version: Int
        var savedAt: Date
        var source: String?
        var accounts: [String: [EventDTO]]   // the account's address, "" when it is not known
        var order: [String]?                 // the addresses in Settings order (the order of the read), for the account dots after a restart
    }

    private static func dto(_ e: Event) -> EventDTO {
        let o = e.origin
        return EventDTO(uid: e.uid, title: e.title, start: e.start, end: e.end, allDay: e.allDay, joinURL: e.joinURL?.absoluteString,
                        location: e.location, source: e.source, pageURL: e.pageURL?.absoluteString,
                        links: e.links.map { LinkDTO(title: $0.title, url: $0.url.absoluteString, symbol: $0.symbol) },
                        origin: OriginDTO(calendarID: o.calendarID, calendarName: o.calendarName, calendarColor: o.calendarColor, account: o.account,
                                          response: o.response.rawValue, organizerIsSelf: o.organizerIsSelf, eventType: o.eventType))
    }
    private static func event(_ d: EventDTO) -> Event {
        let o = d.origin
        return Event(uid: d.uid, title: d.title, start: d.start, end: d.end, allDay: d.allDay, joinURL: d.joinURL.flatMap { URL(string: $0) },
                     location: d.location, source: d.source, pageURL: d.pageURL.flatMap { URL(string: $0) },
                     links: d.links.compactMap { l in URL(string: l.url).map { EventLink(title: l.title, url: $0, symbol: l.symbol) } },
                     origin: EventOrigin(calendarID: o.calendarID, calendarName: o.calendarName, calendarColor: o.calendarColor, account: o.account,
                                         response: Response(rawValue: o.response) ?? .none, organizerIsSelf: o.organizerIsSelf, eventType: o.eventType))
    }
    private static var encoder: JSONEncoder { let e = JSONEncoder(); e.dateEncodingStrategy = .secondsSince1970; e.outputFormatting = [.sortedKeys, .prettyPrinted]; return e }
    private static var decoder: JSONDecoder { let d = JSONDecoder(); d.dateDecodingStrategy = .secondsSince1970; return d }

    /// Replaces the whole file with this read (an account that is not in it any more drops out).
    static func save(raw: [Event], source: String?, at t: Date) {
        var accounts: [String: [EventDTO]] = [:]
        for e in raw { accounts[e.origin.account, default: []].append(dto(e)) }
        var order: [String] = []   // the order of the read: the registry's, then any other address
        for a in CalendarRegistry.shared.accounts.map({ $0.address }) + raw.map({ $0.origin.account }) where accounts[a] != nil && !order.contains(a) { order.append(a) }
        let f = FileDTO(version: version, savedAt: t, source: source, accounts: accounts, order: order)
        if let d = try? encoder.encode(f) { writePrivate(d, to: file) }
    }

    /// The saved list without the meetings that ended before today began. Nil: no file, an unreadable one, or one of another version.
    static func load(now t: Date) -> Loaded? {
        guard let d = try? Data(contentsOf: file), let f = try? decoder.decode(FileDTO.self, from: d), f.version == version else { return nil }
        let startOfToday = Calendar.current.startOfDay(for: t)
        let raw = f.accounts.values.flatMap { $0 }.map(event).filter { $0.end >= startOfToday }.sorted { ($0.start, $0.uid) < ($1.start, $1.uid) }
        return Loaded(raw: raw, savedAt: f.savedAt, source: f.source, accountOrder: f.order ?? [])
    }

    /// Signing out of Google, and nothing else, removes it.
    static func clearAll() { try? FileManager.default.removeItem(at: file) }
}

// MARK: - What the menu knows, and what a finished read changes (pure: the app and the test modes use this one piece)

struct MenuData {
    var events: [Event] = []      // what the menu shows: ticked calendars, each meeting once, declined ones gone
    var loadedRaw: [Event] = []   // what the last read (or the saved file) brought, before the calendar choices
    var lastUpdated: Date?
    var lastError: String?
    var source: String?
    var offline = false           // the last read found no network (the meetings, if any, are kept)

    var offlineReads = 0          // reads in a row that found no network (0 after any other result)
    var lastReadAt: Date?

    /// Offline, and the wait of `OfflineBackoff` since the last read is over.
    func retryDue(at t: Date) -> Bool {
        guard offline else { return false }
        guard let last = lastReadAt else { return true }
        return t.timeIntervalSince(last) >= OfflineBackoff.delay(offlineReads: offlineReads)
    }

    enum Action { case save, clear, nothing }

    /// The meetings kept from the last run, shown at once at launch.
    mutating func restore(_ s: SavedMeetings.Loaded, applying choices: ([Event]) -> [Event]) {
        loadedRaw = s.raw; events = choices(s.raw); lastUpdated = s.savedAt; source = s.source
    }

    /// A read finished. Says what to do with the file.
    mutating func apply(_ r: LoadResult, at t: Date) -> Action {
        let action = applyResult(r, at: t)
        lastReadAt = t
        offlineReads = offline ? offlineReads + 1 : 0
        return action
    }

    private mutating func applyResult(_ r: LoadResult, at t: Date) -> Action {
        if let ev = r.events {
            events = ev; loadedRaw = r.raw ?? ev; lastUpdated = t; source = r.source; lastError = r.problem; offline = false
            return .save
        }
        // a real sign-out, or no source at all (live updates off and no address, or no Calendar app profile): nothing to keep, like the C# core
        if r.signedOut || r.errors.isEmpty {   // the meetings go, memory and file
            events = []; loadedRaw = []; lastUpdated = nil; source = nil; lastError = r.problem; offline = false
            return .clear
        }
        offline = r.offline
        // no network and something to show: keep it and say so in the status row instead of a warning
        lastError = (r.offline && lastUpdated != nil) ? nil : r.problem
        return .nothing
    }

    /// "Offline · updated 09:00", or "Offline · updated Tue 14:05" when that was not today. Nil when the menu is not offline.
    func offlineRow(at t: Date, time: (Date) -> String) -> String? {
        guard offline, let u = lastUpdated else { return nil }
        if Calendar.current.isDate(u, inSameDayAs: t) { return Plain.offlineUpdated(time(u)) }
        return Plain.offlineUpdatedOn(MenuData.dayName.string(from: u), time(u))
    }
    static let dayName: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en"); f.setLocalizedDateFormatFromTemplate("EEE"); return f }()
}
