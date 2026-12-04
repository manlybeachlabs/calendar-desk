import Foundation

// MARK: - Being a gentle guest: safeguards for the live mode
// Live mode asks Google's web endpoint for the user's events with the user's own sign-in. It is unofficial, so it must
// stay quiet and back off at the first sign that Google does not like it:
//   - at most one poll every 5 minutes by timer, and at most one per minute when the menu opens (`RefreshGate`);
//   - after 3 answers in a row that mean "no" (HTTP 401, 403 or 429) live mode pauses for 1 hour (`LiveGuard`), the
//     private calendar address takes over if there is one, and the menu says so in one plain line;
//   - a successful poll resets the count; there are no retries inside a poll after a 429.
// The pause is stored in the settings folder, so restarting the app does not start asking again.

struct LiveGuard: Codable, Equatable {
    static let threshold = 3
    static let pauseSeconds: TimeInterval = 3600

    var failures = 0
    var pausedUntil: Date?

    func isPaused(at t: Date) -> Bool { (pausedUntil ?? .distantPast) > t }

    /// Statuses that mean Google is saying no: sign-in refused, forbidden, too many requests.
    static func countsAsRefusal(_ status: Int) -> Bool { status == 401 || status == 403 || status == 429 }

    /// A poll succeeded: forget the failures.
    mutating func recordSuccess() { failures = 0; pausedUntil = nil }

    /// A poll failed. `status` is the HTTP status when Google answered, nil for other failures (offline, not signed in),
    /// which never count. Returns true when this failure started a pause.
    @discardableResult
    mutating func recordFailure(status: Int?, at t: Date) -> Bool {
        guard let s = status, LiveGuard.countsAsRefusal(s) else { return false }
        failures += 1
        guard failures >= LiveGuard.threshold else { return false }
        pausedUntil = t.addingTimeInterval(LiveGuard.pauseSeconds)
        failures = LiveGuard.threshold - 1   // after the pause one more refusal pauses again at once
        return true
    }
}

/// The guard on disk (`live-guard.json` in the settings folder).
enum LiveGuardStore {
    static var file: URL { Config.dir.appendingPathComponent("live-guard.json") }
    static func load() -> LiveGuard {
        guard let d = try? Data(contentsOf: file) else { return LiveGuard() }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .secondsSince1970
        return (try? dec.decode(LiveGuard.self, from: d)) ?? LiveGuard()
    }
    static func save(_ g: LiveGuard) {
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .secondsSince1970
        if let d = try? enc.encode(g) { writePrivate(d, to: file) }
    }
    /// A new sign-in by the user starts fresh.
    static func reset() { try? FileManager.default.removeItem(at: file) }
}

/// Decides whether a refresh may go out now. The timer (every 5 minutes) and the start always pass; a menu opening or a
/// click on "Refresh now" passes only when the last poll is at least a minute old.
struct RefreshGate {
    enum Trigger { case start, timer, menuOpen, manual, setup, reminder, offlineRetry }   // reminder: the extra reads 60 s before a lead mark and 45 s before a start (REQ-REM-12); offlineRetry: after 30 seconds, then every 55 seconds while the last read found no network (OfflineBackoff), and at once when the network returns (a read that fails offline reaches no answer from Google, so the live guard does not count it; a read that reaches Google is judged by the guard as always)
    static let timerInterval: TimeInterval = 300
    static let minimumGap: TimeInterval = 60

    var lastPoll: Date?

    mutating func allow(_ trigger: Trigger, at t: Date) -> Bool {
        switch trigger {
        case .start, .timer, .setup: break
        case .offlineRetry: return true   // does not count as a poll: while offline a click on Refresh Now must still go out (finished() counts it when it got through)
        case .menuOpen, .manual, .reminder:
            if let last = lastPoll, t.timeIntervalSince(last) < RefreshGate.minimumGap { return false }
        }
        lastPoll = t
        return true
    }

    /// A retry that found the network is a poll like any other: the one-minute gap counts from it.
    mutating func finished(_ trigger: Trigger, offline: Bool, at t: Date) {
        if trigger == .offlineRetry, !offline { lastPoll = t }
    }
}

/// One read at a time (like Windows `_reading` and Linux `_loading`). A trigger that comes while a read runs is skipped without touching the gate;
/// a tick change (.setup) asked for new data, and an offline retry (or the network coming back) asked for the news, so each reads once more when the running read is done.
struct ReadSlot {
    private(set) var running = false
    private var again = false
    mutating func begin() { running = true }
    mutating func skipped(_ t: RefreshGate.Trigger) { if t == .setup || t == .offlineRetry { again = true } }
    /// The read is done: true when a read was asked for meanwhile that must still go out.
    mutating func finish() -> Bool { running = false; defer { again = false }; return again }
}

/// While offline the next read comes after 30 seconds, then every 55 seconds (with the 5 second check the menu is right within a minute after the network is
/// back, also when no network event comes). Any read that is not offline starts again at 30.
enum OfflineBackoff {
    static let first: TimeInterval = 30, steady: TimeInterval = 55
    /// The wait after `offlineReads` offline reads in a row (1: 30 s, 2 and more: 55 s).
    static func delay(offlineReads n: Int) -> TimeInterval { n <= 1 ? first : steady }
}

/// An answer of Google that is not a success. `status` 0 = no HTTP answer.
struct LiveError: Error {
    enum Kind { case notSignedIn, loginUnreadable, http, offline, changed }
    var kind: Kind
    var status = 0
    var detail = ""
}

/// "Live updates (unofficial)" in Settings. On by default; when off, live mode never calls Google. Kept in the settings folder.
enum LiveSetting {
    static var file: URL { Config.dir.appendingPathComponent("live-updates") }
    static var isOn: Bool {
        guard let t = try? String(contentsOf: file, encoding: .utf8) else { return true }
        return t.trimmingCharacters(in: .whitespacesAndNewlines) != "off"
    }
    static func set(_ on: Bool) { writePrivate(Data((on ? "on\n" : "off\n").utf8), to: file) }
}
