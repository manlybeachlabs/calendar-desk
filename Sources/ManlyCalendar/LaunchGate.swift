import Foundation
import CryptoKit

// MARK: - One launch at a time, one tab per click (REQ-BROWSE-22, REQ-BROWSE-23)
// Several requests can arrive at once (ten fast clicks, ten `--open-calendar` processes). Without a gate each of them saw "the app is not
// running yet" or "no window yet" and started it again, and each page request added a tab.
//   - Single flight: after the Calendar app has been started, for `startWindow` seconds (or until its window is on screen) a request
//     without a page is dropped, and a request with a page waits. Of the waiting pages only the latest is opened, once, when the app is up.
//   - Same page, once: the same address asked again within `samePageWindow` seconds is dropped. Other addresses always open.
// The state lives in a small file in the settings folder, guarded by a file lock, because the requests can come from different processes.
// Privacy: the file never holds an address, only the sha256 of it (the gate only compares for equality). Old entries are removed
// before every write, the file is written 0600, and it is deleted when nothing is left in it.

enum Gate {
    static let startWindow = 5.0
    static let samePageWindow = 2.0
    static let pendingMaxAge = 10.0   // a waiting page is dropped from the file when nobody has asked for it this long
}

struct GateState: Codable, Equatable {
    var launchedAt: Double? = nil        // when the app was last started (or restarted) by us
    var pending: String? = nil           // the page that waits for the app to come up (the latest request), as a gateKey
    var pendingAt: Double? = nil         // when that page last waited (a waiting process asks again every quarter second)
    var recent: [String: Double] = [:]   // pages opened in the last moments (gateKey), with the time
}

/// sha256 of the address, in hex. This is all that is ever written to disk.
func gateKey(_ address: String?) -> String? {
    address.map { SHA256.hash(data: Data($0.utf8)).map { String(format: "%02x", $0) }.joined() }
}

extension GateState {
    /// Nothing left that matters: the file can be deleted.
    var isEmpty: Bool { launchedAt == nil && pending == nil && recent.isEmpty }
    /// Forgets what the gate no longer needs (called before every write).
    func pruned(now: Double) -> GateState {
        var s = self
        s.recent = s.recent.filter { now - $0.value < Gate.samePageWindow }
        if let t = s.launchedAt, now - t >= Gate.startWindow { s.launchedAt = nil }
        // A waiting process asks again every 0.25 s, so a pending page nobody asked for lately belongs to a process that is gone.
        if s.pending != nil, s.pendingAt.map({ now - $0 >= Gate.pendingMaxAge }) ?? true { s.pending = nil; s.pendingAt = nil }
        if s.pending == nil { s.pendingAt = nil }
        return s
    }
}

enum GateDecision: Equatable { case proceed, wait, drop(String) }

/// Pure. `appUp`: the Calendar window is on screen, which ends the start window early.
func gateDecision(now: Double, state: GateState, url: String?, appUp: Bool) -> GateDecision {
    if let k = gateKey(url), let t = state.recent[k], now - t < Gate.samePageWindow { return .drop("the same page was just opened") }
    let starting = state.launchedAt.map { now - $0 < Gate.startWindow } ?? false
    if starting && !appUp { return url == nil ? .drop("the app is starting") : .wait }
    return .proceed
}

/// Pure. What a request does to the state when it goes on: the page is remembered, old pages forgotten.
func gateAfterProceed(_ s: GateState, now: Double, url: String?, started: Bool) -> GateState {
    var s = s
    s.recent = s.recent.filter { now - $0.value < Gate.samePageWindow }
    if let k = gateKey(url) { s.recent[k] = now; if s.pending == k { s.pending = nil; s.pendingAt = nil } }
    if started { s.launchedAt = now }
    return s
}

private func gateNow() -> Double { Date().timeIntervalSince1970 }

/// Holds the file lock for the duration of `body`. The state is read before and written after it.
private func withGate<T>(_ body: (inout GateState) -> T) -> T {
    Config.ensureDir()
    let fd = open(Config.dir.appendingPathComponent("calendar-gate.lock").path, O_CREAT | O_RDWR, 0o600)
    if fd >= 0 { flock(fd, LOCK_EX) }
    defer { if fd >= 0 { flock(fd, LOCK_UN); close(fd) } }
    let file = Config.dir.appendingPathComponent("calendar-gate.json")
    var state = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(GateState.self, from: $0) } ?? GateState()
    let before = state
    let result = body(&state)
    state = state.pruned(now: gateNow())
    if state.isEmpty { try? FileManager.default.removeItem(at: file) }
    else if state != before, let data = try? JSONEncoder().encode(state) { FileManager.default.createFile(atPath: file.path, contents: data, attributes: [.posixPermissions: 0o600]) }
    return result
}

/// At app launch and at quit: deletes `calendar-gate.json` (the hashes) so it does not stay for days. It is left alone only
/// while a page is still waiting for the Calendar app to start (a process is using it right now); that entry ages out by itself.
func gateCleanup() {
    let fm = FileManager.default
    guard fm.fileExists(atPath: Config.dir.appendingPathComponent("calendar-gate.json").path) else { return }
    withGate { st in
        let now = gateNow()
        st = st.pruned(now: now)
        if st.pending == nil { st = GateState() }   // withGate deletes the file when the state is empty
    }
}

/// Runs `action` when the gate lets the request through; it returns true when it started the Calendar app (that starts the start window).
/// Returns false when the request was dropped. Blocks while a page waits for the app to come up (at most `startWindow` seconds).
/// `action` runs under the lock, so a second request cannot start the app again while the first one is starting it.
@discardableResult
func gatedOpen(url: String?, appUp: () -> Bool, trace: ((String) -> Void)? = nil, action: () -> Bool) -> Bool {
    var waited = false
    while true {
        let up = appUp()
        enum Step { case done(Bool), sleep }
        let step: Step = withGate { st in
            let now = gateNow()
            if waited, st.pending != gateKey(url) { trace?("dropped: a newer page replaced it"); return .done(false) }
            switch gateDecision(now: now, state: st, url: url, appUp: up) {
            case .drop(let why): trace?("dropped: \(why)"); return .done(false)
            case .wait: st.pending = gateKey(url); st.pendingAt = now; return .sleep
            case .proceed:
                let started = action()
                st = gateAfterProceed(st, now: now, url: url, started: started)
                return .done(true)
            }
        }
        switch step {
        case .done(let ran): return ran
        case .sleep: waited = true; Thread.sleep(forTimeInterval: 0.25)
        }
    }
}

/// For pages that go to the default browser: the same page twice within the window opens once.
func gateAllowsExternal(_ url: String) -> Bool {
    withGate { st in
        let now = gateNow()
        if let t = st.recent[gateKey(url)!], now - t < Gate.samePageWindow { return false }
        st = gateAfterProceed(st, now: now, url: url, started: false)
        return true
    }
}

// MARK: - Plan for starting the app, and the tables that show the gate

struct CalendarStartPlan: Equatable {
    var launch: Bool            // start the app (on the page, when there is one)
    var activateWhenUp: Bool    // bring its window to the front once it is on screen (a cold start leaves it behind the other app)
}
func calendarStartPlan(hasURL: Bool) -> CalendarStartPlan { CalendarStartPlan(launch: true, activateWhenUp: true) }

enum GateTables {
    /// `ManlyCalendar --gate-table`: the gate's decisions at fixed times (nothing is opened).
    static func table() -> [String] {
        var out = ["# the Calendar app was started at t=0; each line is one request at time t (page = address, none = bring to front)"]
        let s0 = GateState(launchedAt: 0)
        func d(_ t: Double, _ url: String?, up: Bool = false, _ st: GateState = s0) -> String {
            switch gateDecision(now: t, state: st, url: url, appUp: up) {
            case .proceed: return "goes on"
            case .wait: return "waits, then opens once if it is the latest"
            case .drop(let why): return "dropped (\(why))"
            }
        }
        for (t, u, up) in [(0.5, nil as String?, false), (4.9, nil, false), (5.0, nil, false), (0.5, "https://a.example/1", false), (4.9, "https://a.example/1", false),
                           (5.0, "https://a.example/1", false), (1.0, nil, true), (1.0, "https://a.example/1", true)] {
            out.append("t=\(t)s, \(u ?? "none")\(up ? ", window already on screen" : ""): \(d(t, u, up: up))")
        }
        out.append("# the same page again, 2 seconds window (page A opened at t=10)")
        let s1 = GateState(launchedAt: 0, recent: [gateKey("A")!: 10])
        for (t, u) in [(10.5, "A"), (11.9, "A"), (12.0, "A"), (10.5, "B")] { out.append("t=\(t)s, page \(u): \(d(t, u, s1))") }
        out.append("# no app started in the last moments: every request goes on")
        out.append("not started, none: " + d(100, nil, GateState()))
        out.append("not started, page: " + d(100, "A", GateState()))
        out.append("# a waiting page whose process is gone (nobody asked for it for 10 s) is forgotten; a fresh one stays")
        let w = GateState(launchedAt: 0, pending: gateKey("A"), pendingAt: 100)
        for t in [104.0, 109.9, 110.0, 200.0] { out.append("t=\(t)s: waiting page \(w.pruned(now: t).pending == nil ? "forgotten" : "kept")") }
        out.append("# starting the app")
        let p = calendarStartPlan(hasURL: true)
        out.append("start the app: \(p.launch ? "yes" : "no"); bring its window to the front once it is on screen: \(p.activateWhenUp ? "yes" : "no")")
        return out
    }

    /// `ManlyCalendar --gate-sim <page|->`: one request through the real gate and lock, with a pretend app (files in the settings folder).
    /// The tests start ten of these at once. The pretend app is "up" one second after it was started.
    static func sim(_ arg: String) {
        let dir = Config.dir
        func log(_ line: String) { appendOpenLog(line, to: dir.appendingPathComponent("sim-events.log")) }
        let started = dir.appendingPathComponent("sim-started")
        func startedAt() -> Double? { (try? String(contentsOf: started, encoding: .utf8)).flatMap { Double($0.trimmingCharacters(in: .whitespacesAndNewlines)) } }
        func running() -> Bool { startedAt() != nil }
        func up() -> Bool { startedAt().map { gateNow() - $0 > 1 } ?? false }
        Config.ensureDir()
        let url: String? = arg == "-" ? nil : arg
        let ran = gatedOpen(url: url, appUp: up) {
            if !running() {
                try? String(gateNow()).write(to: started, atomically: true, encoding: .utf8)
                log("launch \(url ?? "(no page)")"); return true
            }
            log(url.map { "tab \($0)" } ?? "front"); return false
        }
        if !ran { log("dropped \(url ?? "(no page)")") }
    }
}
