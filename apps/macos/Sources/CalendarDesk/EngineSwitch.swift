import Cocoa

// MARK: - Passkeys after an update: the status people see, and moving a running Calendar window onto the engine
// Someone who updates from 0.2.0 or an early 0.2.1 has a Calendar window running on firefoxpwa's engine (no passkeys). Calendar Desk
// then fetches Mozilla's Firefox in the background, and the window keeps running on the old engine until it starts again. This file
// says what is going on (a row in the menu, the note in the "Touch your security key" popup) and asks once to restart the window
// when the engine is ready. Its tabs come back by themselves (Calendar Desk sets browser.startup.page = 3 in the profile: the tabs of
// a normal quit return at the next start) and the Google sign-in stays (the same profile).
// Pure decisions first (tested by --engine-switch-table), then the code that looks at processes and files.

enum PasskeyState: Equatable {
    case none                        // nothing to say: no Calendar window set up, or the engine is ready and no window runs
    case working                     // the Calendar window runs on the engine: passkeys work
    case waiting                     // no engine yet, no download running and none failed (the first try comes soon)
    case downloading(Double?)        // Mozilla's Firefox is downloading (part done, when its size is known)
    case failed(String)              // the last try failed: why, in plain words
    case restartToUse                // the engine is ready, the window still runs on the old one
    case unavailable(String)         // the engine cannot be used (it failed to start, or is older than the profile): why
}

/// Pure. What the person is told about passkeys.
/// `routeUsesEngine`/`routeReason`: what `engineRoute` says for the next start; `windowOnEngine`: the running window's program is ours.
/// `installing`: the new copy is being checked, copied and run once for macOS's first-start check: never "ready" before that ends.
func passkeyState(setUp: Bool, routeUsesEngine: Bool, routeReason: String, engineInstalled: Bool, windowRunning: Bool, windowOnEngine: Bool,
                  downloading: Bool, progress: Double?, failure: String?, installing: Bool = false) -> PasskeyState {
    guard setUp else { return .none }
    if windowRunning, windowOnEngine { return .working }
    if installing { return .downloading(1) }
    if routeUsesEngine { return windowRunning ? .restartToUse : .none }
    if downloading { return .downloading(progress) }
    if let f = failure { return .failed(f) }
    // an engine is there but the route refuses it (failed to start, older than the profile, not verified): fetching will not help
    if engineInstalled || routeReason.contains("failed to start") { return .unavailable(routeReason) }
    return .waiting
}

/// Pure. The menu row for a state (nil: no row). `action`: the row can be clicked (restart the window, or try the download again).
func passkeyMenuRow(_ s: PasskeyState) -> (title: String, action: Bool)? {
    switch s {
    case .none, .working, .unavailable: return nil
    case .waiting: return ("Passkeys: Firefox from Mozilla is downloaded soon", false)
    case .downloading(let p):
        if let p = p, p >= 1 { return ("Passkeys: checking Firefox from Mozilla…", false) }
        return ("Passkeys: downloading Firefox from Mozilla… " + (p.map { "\(Int($0 * 100))%" } ?? ""), false)
    case .failed(let why):
        // a copy Mozilla offered that failed the signature check is not downloaded again until Mozilla offers a newer one
        if passkeyFailureIsRefusal(why) { return ("Passkeys: waiting for a newer Firefox from Mozilla", false) }
        return ("Passkeys: Download Firefox from Mozilla Again", true)
    case .restartToUse: return ("Restart Calendar Window to Turn On Passkeys", true)
    }
}

/// Pure. The line under the menu row when the download failed (why), else nil.
func passkeyMenuDetail(_ s: PasskeyState) -> String? {
    if case .failed(let why) = s { return "Last try failed: \(why)" }
    return nil
}

/// Pure. True for the failure of a copy Mozilla offered that was refused (not a network or disk problem): no retry helps.
func passkeyFailureIsRefusal(_ why: String) -> Bool { why.hasPrefix("Mozilla's") }

let passkeyHintWayOut = "No security key? Click Cancel, then \u{201c}Try another way\u{201d} on the sign-in page to use your password or your phone."

/// Pure. The note in the window's "Touch your security key" popup (nil: the script's own default note).
func passkeyHintText(_ s: PasskeyState) -> String? {
    switch s {
    case .none, .working: return nil
    case .waiting:
        return "Passkeys saved on this Mac or your phone can't be used in this window yet: Calendar Desk is about to download Firefox from Mozilla for them, then asks to restart this window. " + passkeyHintWayOut
    case .downloading(let p):
        let part = p.map { $0 >= 1 ? " (checking it now)" : " (\(Int($0 * 100))% done)" } ?? ""
        return "Passkeys saved on this Mac or your phone can't be used in this window yet: Calendar Desk is downloading Firefox from Mozilla for them\(part), then asks to restart this window. " + passkeyHintWayOut
    case .failed(let why) where passkeyFailureIsRefusal(why):
        return "Passkeys saved on this Mac or your phone need Firefox from Mozilla, and the copy Mozilla offers now did not pass Calendar Desk's signature check (\(why)). Calendar Desk tries the next version Mozilla offers. " + passkeyHintWayOut
    case .failed(let why):
        return "Passkeys saved on this Mac or your phone need Firefox from Mozilla, and Calendar Desk could not download it (\(why)). It tries again within the hour; to try now, choose \u{201c}Download Firefox from Mozilla Again\u{201d} in Calendar Desk's menu in the menu bar. " + passkeyHintWayOut
    case .restartToUse:
        return "Passkeys saved on this Mac or your phone are ready: restart this window to use them (Calendar Desk's menu in the menu bar \u{203a} Restart Calendar Window to Turn On Passkeys). Your tabs and Google sign-in stay. " + passkeyHintWayOut
    case .unavailable:
        return "Passkeys saved on this Mac or your phone can't be used in this window: Firefox from Mozilla did not start on this Mac. " + passkeyHintWayOut
    }
}

enum EngineSwitchStep: String { case nothing, ask, menuOnly }

/// Pure. What happens when the engine is ready and the window runs on the old one: asked once per engine version (a restart closes
/// the window for a few seconds, so it is never done without asking); after that the menu row stays until the window restarts.
func engineSwitchStep(_ s: PasskeyState, askedVersion: String?, version: String?, restarting: Bool) -> EngineSwitchStep {
    guard s == .restartToUse, !restarting else { return .nothing }
    return askedVersion != nil && askedVersion == version ? .menuOnly : .ask
}

// MARK: - Looking at the Mac

enum PasskeyStatus {
    /// The last state computed (written off the main thread, read by the menu: behind a lock).
    private static var stored: PasskeyState = .none
    private static let storeLock = NSLock()
    static var current: PasskeyState {
        get { storeLock.lock(); defer { storeLock.unlock() }; return stored }
        set { storeLock.lock(); stored = newValue; storeLock.unlock() }
    }
    private static let lock = NSLock()
    private static var askedFile: URL { Config.dir.appendingPathComponent("engine-switch-asked") }
    /// The profile file the window's script reads for its passkey note (`passkey-note.txt` next to the boot script).
    static func noteFile(profile: URL) -> URL { DockIcon.folder(profile: profile).appendingPathComponent("passkey-note.txt") }

    /// Recomputes the state, writes the window's note and asks about a restart when it is time. Blocking: off the main thread.
    static func refresh() {
        guard lock.try() else { return }
        defer { lock.unlock() }
        guard let site = calendarSite(), calendarAppIsSetUp() else { current = .none; return }
        let f = Engine.facts()
        var afterRestart = f; afterRestart.windowRunning = false   // the route the window gets when it starts again (a waiting update is swapped in)
        let route = engineRoute(afterRestart)
        let pid = runningPID(siteID: site.id)
        let onEngine = pid.map { runningIsEngine(executable: executablePath(pid: $0), engineExecutable: Engine.executable) } ?? false
        let s = passkeyState(setUp: true, routeUsesEngine: route.useEngine, routeReason: route.reason, engineInstalled: f.installed,
                             windowRunning: pid != nil, windowOnEngine: onEngine, downloading: EngineUpdater.isDownloading,
                             progress: EngineUpdater.progress, failure: EngineUpdater.failureNow(), installing: EngineUpdater.installing)
        current = s
        writeNote(passkeyHintText(s), profile: site.profile)
        let version = f.nextVersion ?? f.version
        let asked = (try? String(contentsOf: askedFile, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
        if engineSwitchStep(s, askedVersion: asked, version: version, restarting: EngineRestart.inProgress) == .ask {
            Config.ensureDir()
            try? (version ?? "").write(to: askedFile, atomically: true, encoding: .utf8)   // once per version, whatever the answer
            DispatchQueue.main.async { EngineRestart.ask() }
        }
    }

    static func refreshAsync() { DispatchQueue.global(qos: .utility).async { refresh() } }

    /// Writes (or removes) the note when it changed.
    static func writeNote(_ text: String?, profile: URL) {
        let file = noteFile(profile: profile)
        let now = try? String(contentsOf: file, encoding: .utf8)
        guard let t = text else { if now != nil { try? FileManager.default.removeItem(at: file) }; return }
        if now == t { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? t.write(to: file, atomically: true, encoding: .utf8)
    }

    private static var timer: Timer?
    /// At the app's start: now (after the first fetch round had its chance to start), every minute, every 3 s while downloading.
    static func start() {
        EngineUpdater.changed = { refreshAsync() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 25) { refreshAsync() }
        var tick = 0
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { _ in
            tick += 1
            if EngineUpdater.isDownloading || tick % 20 == 0 { refreshAsync() }
        }
    }
}

enum EngineRestart {
    /// Set while Calendar Desk restarts the Calendar window: the old window's quit hook asks Calendar Desk to quit too, which is refused then.
    private static var untilStored: Date?
    private static let untilLock = NSLock()
    static var until: Date? {
        get { untilLock.lock(); defer { untilLock.unlock() }; return untilStored }
        set { untilLock.lock(); untilStored = newValue; untilLock.unlock() }
    }
    static var inProgress: Bool { until.map { $0 > Date() } ?? false }

    /// The question, once per engine version. "Later" leaves the menu row.
    static func ask() {
        let a = NSAlert()
        a.messageText = "Turn on passkeys in the Calendar window?"
        a.informativeText = "Firefox from Mozilla is ready, so passkeys saved on this Mac or your phone can work in the Calendar window. "
            + "The window restarts for a few seconds; your tabs and Google sign-in stay.\n\n"
            + "Later: choose \u{201c}Restart Calendar Window to Turn On Passkeys\u{201d} in Calendar Desk's menu when you are ready."
        a.addButton(withTitle: "Restart Window")
        a.addButton(withTitle: "Later")
        if let icon = NSImage(systemSymbolName: "person.badge.key", accessibilityDescription: nil) { a.icon = icon }
        NSApp.activate(ignoringOtherApps: true)
        // answered later, the window may have restarted meanwhile: only while it still runs on the old engine
        if a.runModal() == .alertFirstButtonReturn, PasskeyStatus.current == .restartToUse { restart() }
    }

    /// Restarts the Calendar window on the engine: asks it to quit (as Cmd-Q does, so Firefox saves its tabs; they come back at the
    /// start because the profile has browser.startup.page = 3) and starts it again through the usual cold start, which swaps a
    /// waiting update in and starts the engine.
    static func restart() {
        guard !inProgress, let site = calendarSite(), let bin = firefoxPWAPath(), let pid = runningPID(siteID: site.id) else { return }
        until = Date().addingTimeInterval(60)
        Engine.log("restarting the Calendar window on the engine (asked by the person)")
        DispatchQueue.global(qos: .userInitiated).async {
            defer { DispatchQueue.main.asyncAfter(deadline: .now() + 15) { until = nil; PasskeyStatus.refreshAsync() } }
            let t0 = Date()
            DispatchQueue.main.sync { _ = NSRunningApplication(processIdentifier: pid)?.terminate() }
            for _ in 0..<100 where runningPID(siteID: site.id) != nil { Thread.sleep(forTimeInterval: 0.2) }
            guard runningPID(siteID: site.id) == nil else {
                Engine.log("the Calendar window did not close; no restart")
                DispatchQueue.main.async {
                    let a = NSAlert()
                    a.messageText = "The Calendar window is still open"
                    a.informativeText = "It may be asking something. Quit it (\u{2318}Q) and open it again: it then starts with passkeys turned on."
                    NSApp.activate(ignoringOtherApps: true); a.runModal()
                }
                return
            }
            until = Date().addingTimeInterval(60)
            Engine.log(String(format: "the Calendar window closed after %.1f s; starting it again", Date().timeIntervalSince(t0)))
            gatedOpen(url: nil, appUp: { runningPID(siteID: site.id).map { calendarWindowState(pid: $0) == .visible } ?? false }) {
                Engine.coldStart(site: site, bin: bin, url: nil)
                return true
            }
            let up = runningPID(siteID: site.id)
            let on = up.map { runningIsEngine(executable: executablePath(pid: $0), engineExecutable: Engine.executable) } ?? false
            Engine.log(String(format: "the Calendar window is back after %.1f s, on %@", Date().timeIntervalSince(t0), on ? "the engine" : up == nil ? "nothing (it did not start)" : "firefoxpwa's engine"))
            if let p = up { DispatchQueue.main.async { NSRunningApplication(processIdentifier: p)?.activate(options: [.activateAllWindows]) } }
        }
    }
}

enum EngineSwitchTables {
    /// `CalendarDesk --engine-switch-table`: the passkey state, its words, the restart question, the session file.
    static func table() -> [String] {
        var out = ["# what people are told about passkeys (setUp, route, engine there, window, on engine, downloading, failure)"]
        typealias Row = (String, Bool, Bool, String, Bool, Bool, Bool, Bool, Double?, String?)
        let rows: [Row] = [
            ("not set up", false, false, "no engine installed", false, false, false, false, nil, nil),
            ("after the update, before the first try", true, false, "no engine installed", false, true, false, false, nil, nil),
            ("downloading 45%", true, false, "no engine installed", false, true, false, true, 0.45, nil),
            ("downloading, size unknown", true, false, "no engine installed", false, true, false, true, nil, nil),
            ("downloaded, being checked", true, false, "no engine installed", false, true, false, true, 1.0, nil),
            ("failed: no connection", true, false, "no engine installed", false, true, false, false, nil, "no connection to Mozilla"),
            ("failed: Mozilla's copy refused", true, false, "no engine installed", false, true, false, false, nil, "Mozilla's copy of 161.0.2 did not pass the signature check; a newer version is tried when Mozilla offers one"),
            ("installed, macOS's first-start check still running, window on firefoxpwa", true, true, "ready, version 161.0.1", true, true, false, true, 1.0, nil),
            ("ready, window on firefoxpwa (the owner's case)", true, true, "ready, version 161.0.1", true, true, false, false, nil, nil),
            ("update waiting, window on firefoxpwa", true, true, "the prepared update 161.0.1 is swapped in first; ready", false, true, false, false, nil, nil),
            ("ready, window on the engine", true, true, "ready, version 161.0.1", true, true, true, false, nil, nil),
            ("ready, no window", true, true, "ready, version 161.0.1", true, false, false, false, nil, nil),
            ("engine failed to start", true, false, "engine 161.0.1 failed to start earlier", true, true, false, false, nil, nil),
        ]
        for r in rows {
            let s = passkeyState(setUp: r.1, routeUsesEngine: r.2, routeReason: r.3, engineInstalled: r.4, windowRunning: r.5, windowOnEngine: r.6,
                                 downloading: r.7, progress: r.8, failure: r.9, installing: r.0.hasPrefix("installed, macOS"))
            out.append("\(r.0): \(s)")
            out.append("  menu: " + (passkeyMenuRow(s).map { "\($0.title)\($0.action ? " (clickable)" : "")" } ?? "(no row)") + (passkeyMenuDetail(s).map { " / \($0)" } ?? ""))
            out.append("  note: " + (passkeyHintText(s) ?? "(the script's own note)"))
            for (asked, v, busy) in [(nil, "161.0.1", false), ("161.0.1", "161.0.1", false), ("160.0", "161.0.1", false), (nil, "161.0.1", true)] as [(String?, String?, Bool)] where s == .restartToUse {
                out.append("  asked \(asked ?? "never"), engine \(v ?? "?")\(busy ? ", restarting" : ""): \(engineSwitchStep(s, askedVersion: asked, version: v, restarting: busy).rawValue)")
            }
        }
        return out
    }
}
