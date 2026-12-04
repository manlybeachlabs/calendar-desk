import Cocoa

// MARK: - Preparing the Calendar window early
// In 0.3.0 the whole Calendar app was made when the person clicked "Sign In to Google…": the web app and its profile, macOS's
// first check of the Firefox engine, the windowless first start, the date icon. Measured on a fresh Mac: 15 to 23 seconds behind
// "Getting things ready…". Now the same steps run in the background while the Install step still runs: the web app as soon as
// firefoxpwa is there (while Firefox downloads), the rest as soon as Firefox is in place. Sign In then only opens the window.
// When the background work failed, Sign In does it again the old way and the Welcome window says so.

/// Pure. Whether the background work can start a part: `app` needs firefoxpwa, `firstStart` (and the icon after it) the engine.
enum PrepPart: Int, CaseIterable { case app = 1, firstStart = 2, finish = 3 }
func prepCanStart(_ part: PrepPart, hasFirefoxPWA: Bool, firefoxInPlace: Bool) -> Bool {
    switch part {
    case .app: return hasFirefoxPWA
    case .firstStart, .finish: return hasFirefoxPWA && firefoxInPlace
    }
}

/// Pure. What a waiting part does when what it needs is not there yet: wait while an install runs, else give up (nothing failed:
/// the install did, and it says so itself; Sign In starts the work again).
enum PrepWait: String { case go, wait, giveUp }
func prepWait(canStart: Bool, installRunning: Bool) -> PrepWait { canStart ? .go : (installRunning ? .wait : .giveUp) }

/// Pure. What "Sign In to Google…" does, from the state of the background work.
enum SignInPrep: String { case open, wait, retry, start }
func signInPrep(running: Bool, ready: Bool, failed: Bool) -> SignInPrep {
    if running { return .wait }      // it finishes first, the note shows which part runs
    if ready { return .open }        // everything is there: only the window opens
    if failed { return .retry }      // the background work stopped with an error: the old way, and the note says so
    return .start                    // never started (an older install, or it gave up with the install): done now, with the same notes
}

final class CalendarPrep {
    static let shared = CalendarPrep()
    static let parts = PrepPart.allCases.count

    private let lock = NSLock()
    private var running = false
    private var part: PrepPart?        // the part running now
    private var failure: String?       // why the last run stopped with an error (one line, for the log)
    private var stepFailure: SetupStepFailure?   // the step that failed, when the failure came from a setup step
    private var waiters: [() -> Void] = []
    /// Called on the main thread when the running part changes (the Welcome window updates its note).
    var onProgress: () -> Void = {}

    /// The part running now and whether the last run failed.
    var status: (running: Bool, part: PrepPart?, failed: Bool) { lock.lock(); defer { lock.unlock() }; return (running, part, failure != nil) }

    /// The step the last run failed at (nil: it did not fail, or the failure was not a step's).
    var failedStep: SetupStepFailure? { lock.lock(); defer { lock.unlock() }; return stepFailure }

    /// Everything the window needs is there (and nothing is being made): the web app, its first start and the date icon.
    static func isReady() -> Bool {
        guard let site = calendarSite(), firefoxPWAPath() != nil else { return false }
        return FileManager.default.fileExists(atPath: site.profile.appendingPathComponent("cookies.sqlite").path) || runningPID(siteID: site.id) != nil
    }

    /// Firefox is in place: the engine (the usual way since 0.3.0), or firefoxpwa's own copy once the install script has ended
    /// (its last way out, `firefoxpwa runtime install`, fills that folder in place).
    static func firefoxInPlace(installing: Bool) -> Bool {
        if FileManager.default.fileExists(atPath: Config.engineApp.path), Engine.coldRouteUsesEngine() { return true }
        return FileManager.default.fileExists(atPath: Requirements.runtimeApp.path) && !installing
    }

    /// The install script runs (in the window or in Terminal). Its marker is removed when the script ends; one left behind by a
    /// script that was killed (power loss, forced logout) counts for 2 hours at most, so it never stops the engine updates for good.
    static func installRunning() -> Bool {
        if SetupRunner.shared.running { return true }
        guard let made = (try? FileManager.default.attributesOfItem(atPath: Requirements.runningMarker.path))?[.modificationDate] as? Date else { return false }
        return markerCounts(age: Date().timeIntervalSince(made))
    }
    /// Pure. How long the script's marker counts as a running install.
    static func markerCounts(age: TimeInterval) -> Bool { age >= -60 && age < 2 * 3600 }

    /// Starts the work in the background, unless it runs already or everything is there. Safe to call often.
    func start() {
        if openLogFile() != nil { return }   // tests: nothing is made
        lock.lock()
        if running { lock.unlock(); return }
        running = true; failure = nil; stepFailure = nil; part = nil
        CalendarSetup.stopEarly.set(false)   // a new run warms up fully unless Sign In asks it to hurry (after this call)
        lock.unlock()
        DispatchQueue.global(qos: .userInitiated).async { self.work() }
    }

    /// Runs `then` on the main thread once no work runs (at once when none does).
    func whenDone(_ then: @escaping () -> Void) {
        lock.lock()
        if running { waiters.append(then); lock.unlock(); return }
        lock.unlock()
        DispatchQueue.main.async(execute: then)
    }

    private func setPart(_ p: PrepPart) {
        lock.lock(); part = p; lock.unlock()
        DispatchQueue.main.async { self.onProgress() }
    }

    /// Waits (every 0.3 s) until the part can start; false when the install ended without what the part needs.
    private func waitFor(_ p: PrepPart) -> Bool {
        while true {
            let installing = CalendarPrep.installRunning()   // read once: the script may end between two reads
            let can = prepCanStart(p, hasFirefoxPWA: firefoxPWAPath() != nil, firefoxInPlace: p == .app || CalendarPrep.firefoxInPlace(installing: installing))
            switch prepWait(canStart: can, installRunning: installing) {
            case .go: return true
            case .giveUp: return false
            case .wait: Thread.sleep(forTimeInterval: 0.3)
            }
        }
    }

    /// Sign In is waiting: the windowless first start skips its extra warm-up (CalendarSetup.prepareProfile).
    func hurry() { CalendarSetup.stopEarly.set(true) }

    private func work() {
        let t0 = Date()
        var times: [String] = []
        var failed: String?
        var stepFailure: SetupStepFailure?
        func lap(_ name: String, _ since: Date) { times.append(String(format: "%@ %.1f s", name, Date().timeIntervalSince(since))) }
        var said: [String] = []   // the setup's own lines for step 4 ("already prepared", "already running"), for the log
        let setup = CalendarSetup(log: { line in if line.hasPrefix("  already") { said.append(line.trimmingCharacters(in: .whitespaces)) } })
        do {
            if !CalendarPrep.isReady() || SetupStep.fake != nil {
                if waitFor(.app) {
                    setPart(.app); var t = Date()
                    let made = try setup.makeApp(); lap("web app and profile", t)
                    if SetupStep.fake == .engine { throw SetupStepFailure.fake(.engine) }   // the engine's download is the install's; tests fail it here, before anything starts
                    if waitFor(.firstStart) {
                        setPart(.firstStart); t = Date()
                        // Developer only (evidence pictures): NEXTCAL_FAKE_PREP_FAIL=1 makes every background run fail here until Sign In
                        // asks for it, so the way Sign In does it again (and says so) can be seen in the real app.
                        if ProcessInfo.processInfo.environment["NEXTCAL_FAKE_PREP_FAIL"] == "1", !CalendarSetup.stopEarly.isSet {
                            throw SetupFailure.failed("simulated failure (NEXTCAL_FAKE_PREP_FAIL)")
                        }
                        try setup.firstStart(made); lap("first start without a window", t)
                        setPart(.finish); t = Date()
                        try setup.finish(); lap("icon and starter", t)
                    } else {
                        times.append("Firefox not in place: the install did not finish")
                        // the engine's download is the install script's: when it ended without the engine, the log says which step it was
                        SetupStepFailure(step: .engine, command: "firefoxpwa runtime install", status: nil, output: "the browser engine is not in place after the install ended").record()
                    }
                } else { times.append("firefoxpwa not there: the install did not finish") }
            }
        } catch {
            failed = error.localizedDescription
            if let f = error as? SetupStepFailure { f.record(); stepFailure = f }
        }
        if let f = failed { logDetail("calendar window: the early preparation failed (\(f)); Sign In prepares it again") }
        else if !times.isEmpty {
            let notes = (said + (CalendarSetup.stopEarly.isSet ? ["Sign In asked it to hurry"] : [])).map { "; " + $0 }.joined()
            logDetail(String(format: "calendar window: prepared early in %.1f s (", Date().timeIntervalSince(t0)) + times.joined(separator: ", ") + notes + ")")
        }
        lock.lock()
        running = false; part = nil; failure = failed; self.stepFailure = stepFailure
        let w = waiters; waiters = []
        lock.unlock()
        DispatchQueue.main.async { self.onProgress(); w.forEach { $0() } }
    }

    /// `CalendarDesk --prep-table`: what the background work and Sign In do in each case (nothing is made).
    static func table() -> [String] {
        var out = ["# can a part start? (firefoxpwa there, Firefox in place)"]
        for p in PrepPart.allCases { for pwa in [true, false] { for ff in [true, false] {
            out.append("\(p) firefoxpwa \(pwa ? "yes" : "no"), Firefox \(ff ? "yes" : "no"): \(prepCanStart(p, hasFirefoxPWA: pwa, firefoxInPlace: ff) ? "starts" : "not yet")")
        } } }
        out.append("# not yet: wait or give up")
        for can in [true, false] { for inst in [true, false] {
            out.append("can start \(can ? "yes" : "no"), install running \(inst ? "yes" : "no"): \(prepWait(canStart: can, installRunning: inst).rawValue)")
        } }
        out.append("# the install script's marker (left behind when the script was killed)")
        for (age, what) in [(0.0, "just written"), (1800, "30 minutes old"), (7199, "almost 2 hours old"), (7200, "2 hours old"), (86400, "a day old")] {
            out.append("marker \(what): \(markerCounts(age: age) ? "install running" : "ignored")")
        }
        out.append("# Sign In to Google…")
        for r in [true, false] { for ready in [true, false] { for f in [true, false] {
            out.append("work running \(r ? "yes" : "no"), ready \(ready ? "yes" : "no"), failed \(f ? "yes" : "no"): \(signInPrep(running: r, ready: ready, failed: f).rawValue)")
        } } }
        out.append("# the note while Sign In waits")
        for p in PrepPart.allCases { out.append("part \(p.rawValue): \(Strings.preparingStep(p.rawValue, of: parts))") }
        out.append("after a failure: \(Strings.preparingAgain)")
        return out
    }
}

/// Test modes of the setup errors (`--setup-errors`, `--prep-run`).
enum SetupErrorTables {
    /// Each step: the line the Welcome window shows and the log line (filtered, from the test hook's made-up failure).
    static func lines() -> [String] {
        var out: [String] = []
        for step in SetupStep.allCases {
            let f = SetupStepFailure.fake(step)
            out.append("== step \(step.rawValue)")
            out.append("window: \(Strings.setupError(f))")
            out.append("stage: \(ReportFilter.apply(f.stageText, home: NSHomeDirectory(), user: NSUserName(), known: []))")
            out.append("log: " + ReportFilter.apply(f.logLine, home: NSHomeDirectory(), user: NSUserName(), known: []))
        }
        out.append("== unknown")
        out.append("window: \(Strings.setupError(nil))")
        out.append("== no command (a file that could not be written)")
        let w = SetupStepFailure(step: .settings, command: "", status: nil, output: "The file \u{201C}user.js\u{201D} could not be saved")
        out.append("window: \(Strings.setupError(w))"); out.append("stage: \(w.stageText)"); out.append("log: \(w.logLine)")
        out.append("== a real command")
        let r = SetupStepFailure(step: .site, command: "/A/firefoxpwa site install data:application/manifest+json;base64,e30= --document-url https://calendar.google.com/calendar/u/0/r --name Calendar --profile P1", status: 1,
                                 output: (1...12).map { "line \($0)" }.joined(separator: "\n"))
        out.append("stage: \(r.stageText)"); out.append("log: " + ReportFilter.apply(r.logLine, home: NSHomeDirectory(), user: NSUserName(), known: []))
        return out
    }

    /// The early preparation, twice (Sign In's retry is the second run): what the Welcome window would say after each, no window opens.
    static func prepRun() -> [String] {
        var out: [String] = []
        let prep = CalendarPrep.shared
        for n in 1...2 {
            prep.start()
            while prep.status.running { Thread.sleep(forTimeInterval: 0.05) }
            let st = prep.status
            out.append("run \(n): failed=\(st.failed) shows: \(st.failed ? Strings.setupError(prep.failedStep) : "(nothing)")")
        }
        return out
    }
}
