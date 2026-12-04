import Cocoa

// MARK: - Setting up the Calendar app
// The "Calendar app" is calendar.google.com run as its own Mac app by firefoxpwa (a real Firefox engine, so Google sign-in
// just works). This file does what the old shell scripts did, with nothing but the Mac itself: no Python, no Terminal.
// It is safe to run again: it only re-applies the settings.

/// firefoxpwa: the small program that runs a web page as its own Mac app.
/// Calendar Desk carries its own copy (Contents/Helpers/firefoxpwa, its files in Contents/Resources/firefoxpwa; built by
/// scripts/build-firefoxpwa.sh) and prefers it. A Homebrew copy (how 0.2.0 installed it) is used only when the app has none
/// (a developer build). NEXTCAL_FIREFOXPWA overrides the search (tests): a path, or "none" for "not installed".
func firefoxPWAPath() -> String? {
    if let p = ProcessInfo.processInfo.environment["NEXTCAL_FIREFOXPWA"], !p.isEmpty { return p == "none" ? nil : p }
    let chosen = chooseFirefoxPWA()
    BundledFirefoxPWA.syncEnvironment(bin: chosen)   // the choice can change while the app runs (brew upgrade, brew uninstall)
    return chosen
}

private func chooseFirefoxPWA() -> String? {
    let candidates = ProcessInfo.processInfo.environment["NEXTCAL_HOMEBREW_FIREFOXPWA"].map { [$0] }   // tests: a fake Homebrew copy
        ?? ["/opt/homebrew/bin/firefoxpwa", "/usr/local/bin/firefoxpwa"]
    let brew = candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    return pickFirefoxPWA(hasBundled: BundledFirefoxPWA.executable != nil, hasHomebrew: brew != nil) == .bundled ? BundledFirefoxPWA.executable?.path : brew
}

/// Pure. Which firefoxpwa runs. The one inside Calendar Desk whenever the app carries it, by its full path, whatever Homebrew has
/// (an Intel Homebrew in /usr/local, kept from an Intel Mac, as Calendar Desk 0.2 used it, runs through Rosetta and started the
/// Calendar window through Rosetta too; a newer Homebrew copy is not used either). Both use one data folder, so the Calendar app
/// keeps its site, profile, tabs and sign-in. Homebrew's only for a build without its own (a developer build); nothing is uninstalled.
enum FirefoxPWAChoice: String { case bundled, homebrew, none }
func pickFirefoxPWA(hasBundled: Bool, hasHomebrew: Bool) -> FirefoxPWAChoice { hasBundled ? .bundled : hasHomebrew ? .homebrew : .none }

/// The firefoxpwa inside Calendar Desk.app. It does not know where its own files are, so it needs FFPWA_SYSDATA (its userchrome
/// files) and FFPWA_EXECUTABLES (its folder, which it writes into the app file it makes). `exportForChildren()` sets both in
/// Calendar Desk's own environment at launch, so every start of it (setup, window, rename) inherits them.
enum BundledFirefoxPWA {
    /// The app's own folder; NEXTCAL_BUNDLE_DIR (tests) stands in for it.
    static var bundle: URL { Config.envPath("NEXTCAL_BUNDLE_DIR") ?? Bundle.main.bundleURL }
    static var helpers: URL { bundle.appendingPathComponent("Contents/Helpers") }
    static var dataDir: URL { bundle.appendingPathComponent("Contents/Resources/firefoxpwa") }
    /// The program, when this copy of the app has it and its userchrome files.
    static var executable: URL? {
        let exe = helpers.appendingPathComponent("firefoxpwa")
        let fm = FileManager.default
        guard fm.isExecutableFile(atPath: exe.path),
              fm.fileExists(atPath: dataDir.appendingPathComponent("userchrome/profile/chrome/pwa/chrome.sys.mjs").path) else { return nil }
        return exe
    }
    /// Our version, from the first line of SOURCE.txt ("firefoxpwa 2.20.1 (PWAsForFirefox), ...").
    static var version: String? {
        guard let t = try? String(contentsOf: dataDir.appendingPathComponent("SOURCE.txt"), encoding: .utf8) else { return nil }
        let w = t.split(separator: " ", maxSplits: 2)
        return w.count >= 2 && w[0] == "firefoxpwa" ? String(w[1]) : nil
    }
    /// Pure. The variables a start of `bin` needs: none for a Homebrew copy (it knows its folders), two for ours.
    static func environment(bin: String, helpers: String, dataDir: String) -> [String: String] {
        URL(fileURLWithPath: bin).deletingLastPathComponent().standardized.path == URL(fileURLWithPath: helpers).standardized.path
            ? ["FFPWA_SYSDATA": dataDir, "FFPWA_EXECUTABLES": helpers] : [:]
    }
    static func environment(bin: String) -> [String: String] { environment(bin: bin, helpers: helpers.path, dataDir: dataDir.path) }
    /// At launch (and at every lookup of firefoxpwa): when the firefoxpwa in use is ours, its two variables are in this process's
    /// environment, which every start of it inherits; when it is Homebrew's (or none), ours are taken out again, so a Homebrew copy
    /// never reads our files.
    static func exportForChildren() { _ = firefoxPWAPath() }
    private static let lock = NSLock()
    static func syncEnvironment(bin: String?) {
        let wanted = bin.map { environment(bin: $0) } ?? [:]
        lock.lock(); defer { lock.unlock() }
        for k in ["FFPWA_SYSDATA", "FFPWA_EXECUTABLES"] {
            let now = ProcessInfo.processInfo.environment[k]
            if let v = wanted[k] { if now != v { setenv(k, v, 1) } }
            else if now != nil, now == environment(bin: helpers.appendingPathComponent("firefoxpwa").path)[k] { unsetenv(k) }   // only ours
        }
    }
}

/// NEXTCAL_BREW overrides the search (tests): a path, or "none".
func homebrewPath() -> String? {
    if let p = ProcessInfo.processInfo.environment["NEXTCAL_BREW"], !p.isEmpty { return p == "none" ? nil : p }
    return ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].first { FileManager.default.isExecutableFile(atPath: $0) }
}

enum SetupFailure: LocalizedError {
    case needsFirefoxPWA
    case failed(String)
    var errorDescription: String? {
        switch self {
        case .needsFirefoxPWA: return "firefoxpwa is not installed yet."
        case .failed(let m): return m
        }
    }
}

/// The steps of the Calendar window's setup that can fail, by id (docs/spec-report-problem.md): the id is in the log and the tests.
enum SetupStep: String, CaseIterable {
    case profile, site, settings, firstStart = "first-start", engine
    /// What the Welcome window says when this step failed.
    var errorLine: String {
        switch self {
        case .profile: return Strings.setupErrorProfile
        case .site: return Strings.setupErrorSite
        case .settings: return Strings.setupErrorSettings
        case .firstStart: return Strings.setupErrorFirstStart
        case .engine: return Strings.setupErrorEngine
        }
    }
    /// The line up to its first sentence, without the final full stop (the report's stage text; the same as the core's SetupStep.Short).
    var short: String {
        let l = errorLine
        let s = l.range(of: ". ").map { String(l[..<$0.lowerBound]) } ?? l
        var t = Substring(s); while t.hasSuffix(".") { t = t.dropLast() }
        return String(t)
    }
    /// `NEXTCAL_FAKE_SETUP_FAIL=<id>` (tests, evidence pictures): that step fails at its start, before it runs anything.
    static var fake: SetupStep? { ProcessInfo.processInfo.environment["NEXTCAL_FAKE_SETUP_FAIL"].flatMap { SetupStep(rawValue: $0) } }
}

/// A setup step that failed: which step, the command line, its exit status (nil: no command ran) and the end of its output.
struct SetupStepFailure: LocalizedError {
    let step: SetupStep, command: String, status: Int32?, output: String
    var errorDescription: String? { output }
    /// "firefoxpwa site install": the program and its sub-commands, no options and no values.
    var shortCommand: String {
        let words = command.split(separator: " ").map(String.init)
        guard let first = words.first else { return "" }
        let rest = words.dropFirst().prefix { !$0.hasPrefix("-") && !$0.contains(":") && !$0.contains("/") && !$0.hasPrefix("\"") }.prefix(2)
        return ([URL(fileURLWithPath: first).lastPathComponent] + rest).joined(separator: " ")
    }
    /// The step's short line (no full stop), then "(command, exit status N)": the "Setup stage" of the report.
    var stageText: String {
        let c = shortCommand
        if c.isEmpty { return step.short }
        return step.short + " (" + c + (status.map { ", exit status \($0)" } ?? "") + ")"
    }
    /// `setup failed: step=<id> command="…" exit=<n|none> output: <last 10 lines joined with " | ">`, before the filter.
    var logLine: String {
        let last = output.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.suffix(10)
        return "setup failed: step=\(step.rawValue) command=\"\(command)\" exit=\(status.map(String.init) ?? "none") output: " + last.joined(separator: " | ")
    }
    /// The test hook's failure: a made-up command, exit status 1 and an output line with an email address and the home folder.
    static func fake(_ step: SetupStep) -> SetupStepFailure {
        SetupStepFailure(step: step, command: ["firefoxpwa profile create --name Calendar", "firefoxpwa site install --name Calendar", "write user.js", "firefoxpwa site launch --direct-launch", "firefoxpwa runtime install"][SetupStep.allCases.firstIndex(of: step) ?? 0], status: 1,
                         output: "simulated failure (NEXTCAL_FAKE_SETUP_FAIL): signed in as someone@example.com, see \(NSHomeDirectory())/log.txt")
    }
    /// Writes the line to manly-calendar.log, passed through the report filter, and remembers it for the report. Runs on the main thread
    /// (the meeting titles for the filter and the remembered failure belong to it); a test mode with no main loop does it at once.
    func record() {
        let work = {
            ProblemReport.setSetupFailure(self)
            logDetail(self.logLine)
            SetupLog.failed(self.logLine)
        }
        if Thread.isMainThread || !ProblemReport.mainLoopRuns { work() } else { DispatchQueue.main.async(execute: work) }
    }
}

/// Runs a program and reports each line of its output as it appears.
func runStreaming(_ path: String, _ args: [String], log: @escaping (String) -> Void) throws -> (status: Int32, output: String) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    NativeArch.prefer(p)   // firefoxpwa's site and runtime installs run natively on Apple silicon
    var env = ProcessInfo.processInfo.environment
    env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
    env["HOMEBREW_NO_ENV_HINTS"] = "1"
    p.environment = env
    let pipe = Pipe()
    p.standardOutput = pipe; p.standardError = pipe
    let lock = NSLock(); var all = ""
    pipe.fileHandleForReading.readabilityHandler = { h in
        let d = h.availableData
        guard !d.isEmpty else { return }
        let s = String(decoding: d, as: UTF8.self)
        lock.lock(); all += s; lock.unlock()
        for line in s.split(whereSeparator: \.isNewline) { log(String(line)) }
    }
    try p.run()
    p.waitUntilExit()
    pipe.fileHandleForReading.readabilityHandler = nil
    lock.lock(); defer { lock.unlock() }
    return (p.terminationStatus, all)
}

final class CalendarSetup {
    static let appName = CalendarAppName.wanted   // the Calendar app is called like the product
    static let startURL = "https://calendar.google.com/calendar/u/0/r"

    let dryRun: Bool
    let log: (String) -> Void
    init(dryRun: Bool = false, log: @escaping (String) -> Void) { self.dryRun = dryRun; self.log = log }

    private func step(_ n: Int, _ text: String) { log("Step \(n): \(text)") }

    private func commandLine(_ bin: String, _ args: [String]) -> String { ([bin] + args).joined(separator: " ") }

    /// Runs `bin args` (or, in a dry run, only says that it would).
    @discardableResult
    private func tool(_ step: SetupStep, _ bin: String, _ args: [String]) throws -> String {
        let safe = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_./:=@%+,-")
        let line = "  $ " + ([bin] + args).map { $0.unicodeScalars.allSatisfy(safe.contains) ? $0 : "\"\($0)\"" }.joined(separator: " ")
        if dryRun { log(line); return "" }
        SetupLog.run(step: step, command: commandLine(bin, args))
        let r: (status: Int32, output: String)
        do { r = try runStreaming(bin, args) { self.log("  " + $0) } }
        catch { SetupLog.done(step: step, status: nil, output: error.localizedDescription); throw error }
        SetupLog.done(step: step, status: r.status, output: r.output)
        guard r.status == 0 else { throw SetupStepFailure(step: step, command: commandLine(bin, args), status: r.status, output: r.output.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return r.output
    }

    /// The manifest of the web app as a data: URL (calendar.google.com has no manifest of its own).
    static func manifestDataURL(name: String) -> String {
        let manifest = "{\"name\":\"\(name)\",\"short_name\":\"\(name)\",\"start_url\":\"\(startURL)\",\"scope\":\"https://calendar.google.com/\",\"display\":\"standalone\"}"
        return "data:application/manifest+json;base64," + Data(manifest.utf8).base64EncodedString()
    }

    /// Keeps one `user_pref` of the profile's user.js: removes any old line for the key, then adds ours.
    static func setPref(_ key: String, _ value: String, in file: URL) throws {
        let old = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        var lines = old.split(separator: "\n", omittingEmptySubsequences: true).map(String.init).filter { !$0.contains("\"\(key)\"") }
        lines.append("user_pref(\"\(key)\", \(value));")
        try (lines.joined(separator: "\n") + "\n").write(to: file, atomically: true, encoding: .utf8)
    }

    static let prefs: [(key: String, value: String, why: String)] = [
        ("firefoxpwa.enableTabsMode", "true", "tab bar"),
        ("firefoxpwa.linksTarget", "3", "links open in a new tab"),
        ("firefoxpwa.launchType", "1", "pages opened from the menu bar use a new tab of the running window"),
        ("browser.warnOnQuitShortcut", "false", "⌘Q quits without asking \"Quit Firefox?\""),
        ("browser.warnOnQuit", "false", "closing the window never asks a question that names Firefox"),
        ("browser.tabs.warnOnClose", "false", "closing a window with several tabs does not ask"),
        ("browser.sessionstore.resume_from_crash", "false", "after a crash or kill the app opens normally, with no Restore Session page"),
        ("toolkit.startup.max_resumed_crashes", "-1", "after several crashes Firefox never offers Troubleshoot Mode"),
        ("browser.startup.page", "3", "the tabs of a normal quit come back at the next start"),
        // first-run notices of the browser engine that name Firefox (seen in a clean Mac): never in the Calendar window
        ("datareporting.policy.dataSubmissionPolicyBypassNotification", "true", "no \"Firefox automatically sends some data to Mozilla\" bar"),
        ("browser.shell.checkDefaultBrowser", "false", "never asks to be the default browser"),
        ("browser.aboutwelcome.enabled", "false", "no Firefox welcome page"),
        ("trailhead.firstrun.didSeeAboutWelcome", "true", "no Firefox welcome page"),
    ]

    /// The windowless first start (step 4; `CalendarDesk --prepare-profile <firefoxpwa> <site id> <profile folder>` runs it alone, to
    /// test it on a throwaway web app): the engine runs headless with CALENDAR_DESK_PREPARE set, until the profile is written.
    static func prepareProfile(pwa: String, siteID: String, profile: URL) throws {
        let p = Process()
        var env = ProcessInfo.processInfo.environment
        if Engine.coldRouteUsesEngine() {
            // On Calendar Desk's own engine (always there after a new install): firefoxpwa's start would first re-sign its whole
            // Firefox copy (measured: up to a minute on a slow disk). The profile files firefoxpwa would copy are copied here.
            Engine.syncProfileFiles(profile: profile, firefoxpwa: pwa)
            // Started by `open`, not as our child (enginePrepareOpenArguments says why: macOS 27's "Data Access Blocked").
            // `open` returns at once; the engine is found and stopped below by its site id, as before.
            p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            p.arguments = enginePrepareOpenArguments(app: Config.engineApp.path, siteID: siteID, profile: profile.path)
        } else {
            p.executableURL = URL(fileURLWithPath: pwa); p.arguments = ["site", "launch", "--direct-launch", siteID]
            NativeArch.prefer(p)   // on Apple silicon, never through Rosetta
            env["MOZ_HEADLESS"] = "1"             // the browser engine runs with no window
            env["CALENDAR_DESK_PREPARE"] = "1"    // the script inside it neither starts nor quits the menu bar part
        }
        p.environment = env
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        try p.run()
        let cookies = profile.appendingPathComponent("cookies.sqlite").path
        for _ in 0..<200 {   // up to 20 s: until the first start has written the cookie database
            if FileManager.default.fileExists(atPath: cookies) { break }
            Thread.sleep(forTimeInterval: 0.1)
        }
        Thread.sleep(forTimeInterval: 3)   // let the first start finish writing the profile
        // Run early (during the Install step), it may go on until Firefox has written its startup caches (about 5 seconds into a
        // first start): the window's first real start is then as quick as a later one (measured: about 2.7 s instead of 4 s from
        // the start to Google's page). Sign In does not wait for this part: it asks to stop at once (`stopEarly`).
        let caches = profile.appendingPathComponent("startupCache/scriptCache.bin").path
        for _ in 0..<60 where !stopEarly.isSet && !FileManager.default.fileExists(atPath: caches) { Thread.sleep(forTimeInterval: 0.1) }
        if !stopEarly.isSet, FileManager.default.fileExists(atPath: caches) { Thread.sleep(forTimeInterval: 0.5) }   // the files written with it
        stopPreparedApp(siteID: siteID, launcher: p, profile: profile)
    }

    /// Set by Sign In while the windowless first start runs early: it stops as soon as the profile is complete, without the extra warm-up.
    static let stopEarly = Flag()
    final class Flag {
        private let lock = NSLock(); private var value = false
        var isSet: Bool { lock.lock(); defer { lock.unlock() }; return value }
        func set(_ v: Bool) { lock.lock(); value = v; lock.unlock() }
    }

    /// Ends the windowless first start: asks the engine to quit (it saves its profile), forces it after 5 seconds, and removes the
    /// tab list it saved, so the first real start opens one tab, the one asked for.
    static func stopPreparedApp(siteID: String, launcher: Process, profile: URL) {
        // only the windowless start: a Calendar window that is on screen (the person opened it meanwhile) is never stopped
        if let pid = runningPID(siteID: siteID), calendarWindowState(pid: pid) == .visible {
            if launcher.isRunning { launcher.terminate() }
            return
        }
        if let pid = runningPID(siteID: siteID) {
            kill(pid, SIGTERM)
            for _ in 0..<50 where runningPID(siteID: siteID) != nil { Thread.sleep(forTimeInterval: 0.1) }
            if let still = runningPID(siteID: siteID) { kill(still, SIGKILL) }
        }
        if launcher.isRunning { launcher.terminate() }
        for name in ["sessionstore.jsonlz4", "sessionstore-backups"] {
            try? FileManager.default.removeItem(at: profile.appendingPathComponent(name))
        }
    }

    /// All the steps. Blocking: call it off the main thread. Throws `.needsFirefoxPWA` when the helper program is missing.
    /// The Welcome window runs the same three parts one by one in the background while the Install step still runs
    /// (CalendarPrep.swift): `makeApp` needs only firefoxpwa, `firstStart` and `finish` need the Firefox engine in place.
    func run() throws {
        let made = try makeApp()
        try firstStart(made)
        try finish()
    }

    /// What `makeApp` made (or found): the firefoxpwa in use, the web app and its profile folder.
    struct Made { let pwa: String; let siteID: String; let profileDir: URL }

    /// Steps 1 to 3: finds firefoxpwa, creates the web app and its profile (once), applies the settings. Needs no Firefox engine.
    @discardableResult
    func makeApp() throws -> Made {
        let name = CalendarSetup.appName
        step(1, "looking for firefoxpwa")
        var bin = firefoxPWAPath()
        if let b = bin { log("  found \(b)") }
        else if dryRun { log("  not found: the Welcome window would offer to install it with Homebrew first"); bin = "firefoxpwa" }
        guard let pwa = bin else { throw SetupFailure.needsFirefoxPWA }

        var siteID: String, profileID: String
        step(2, "creating the Calendar app (once)")
        if !dryRun, let f = SetupStep.fake, f == .profile || f == .site { throw SetupStepFailure.fake(f) }
        if let existing = calendarSite() {
            siteID = existing.id; profileID = existing.profile.lastPathComponent
            log("  the Calendar app already exists (\(existing.name)); only its settings are re-applied")
        } else {
            let out = try tool(.profile, pwa, ["profile", "create", "--name", name])
            profileID = out.components(separatedBy: "Profile created: ").last?.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
            if dryRun { profileID = "<profile id>" }
            guard !profileID.isEmpty, out.contains("Profile created: ") || dryRun else { throw SetupStepFailure(step: .profile, command: commandLine(pwa, ["profile", "create"]), status: 0, output: out) }
            let manifest = CalendarSetup.manifestDataURL(name: name)
            let out2 = try tool(.site, pwa, ["site", "install", manifest, "--document-url", CalendarSetup.startURL, "--name", name, "--profile", profileID])
            siteID = out2.components(separatedBy: "Web app installed: ").last?.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
            if dryRun { siteID = "<site id>" }
            guard !siteID.isEmpty, out2.contains("Web app installed: ") || dryRun else { throw SetupStepFailure(step: .site, command: commandLine(pwa, ["site", "install"]), status: 0, output: out2) }
            log("  installed \(name)")
        }

        step(3, "applying the settings of the app (tabs on, links in new tabs)")
        let profileDir = Config.pwaBase.appendingPathComponent("profiles/\(profileID)")
        if dryRun {
            for p in CalendarSetup.prefs { log("  \(profileDir.path)/user.js: user_pref(\"\(p.key)\", \(p.value));   // \(p.why)") }
            log("  \(profileDir.path)/chrome/user/boot.sys.mjs and dock-icon.icns   // keeps today's date on the Dock icon while the app runs")
        } else {
            if SetupStep.fake == .settings { throw SetupStepFailure.fake(.settings) }
            do {
                try FileManager.default.createDirectory(at: profileDir, withIntermediateDirectories: true)
                for p in CalendarSetup.prefs { try CalendarSetup.setPref(p.key, p.value, in: profileDir.appendingPathComponent("user.js")) }
            } catch { throw SetupStepFailure(step: .settings, command: "", status: nil, output: error.localizedDescription) }
            if let icns = DateIcon.icns(date: now(), dark: DateIcon.systemIsDark) { _ = try? DockIcon.install(profile: profileDir, icns: icns) }   // so the very first start already has it
            Engine.applyStarter()   // the app file opens Calendar Desk (the Welcome window) from the start, never firefoxpwa's own start
            log("  done")
        }
        return Made(pwa: pwa, siteID: siteID, profileDir: profileDir)
    }

    /// Step 4: the windowless first start (also where macOS checks the Firefox engine the first time it runs).
    func firstStart(_ made: Made) throws {
        let (pwa, siteID, profileDir) = (made.pwa, made.siteID, made.profileDir)
        // The window opens only when the person clicks "Sign In to Google…" (the owner saw it open on Google's sign-in while the
        // Welcome window still asked them to click): this first start has no window, no Dock icon, and leaves no tab behind.
        step(4, "preparing the app once, with no window (a profile is only complete after its first start)")
        if !dryRun, SetupStep.fake == .firstStart { throw SetupStepFailure.fake(.firstStart) }
        let cookies = profileDir.appendingPathComponent("cookies.sqlite").path
        if dryRun {
            log("  $ on Calendar Desk's engine: open -n -g -j --env MOZ_HEADLESS=1 --env CALENDAR_DESK_PREPARE=1 --env MOZ_CRASHREPORTER_DISABLE=1 -a <engine> --args …; otherwise: MOZ_HEADLESS=1 CALENDAR_DESK_PREPARE=1 \(pwa) site launch --direct-launch \(siteID)   (only for a new profile and when the app is not running; stopped once the profile is written, its saved tabs removed)")
        } else if let pid = runningPID(siteID: siteID) {
            log("  already running (process \(pid): \(executablePath(pid: pid) ?? "?"))")
        } else if FileManager.default.fileExists(atPath: cookies) {
            log("  already prepared")
        } else {
            log("  preparing (about 10 seconds, no window)…")
            let startCommand = commandLine(pwa, ["site", "launch", "--direct-launch"])
            SetupLog.run(step: .firstStart, command: startCommand)
            do { try CalendarSetup.prepareProfile(pwa: pwa, siteID: siteID, profile: profileDir); SetupLog.done(step: .firstStart, status: 0, output: "") }
            catch { SetupLog.done(step: .firstStart, status: nil, output: error.localizedDescription); throw SetupStepFailure(step: .firstStart, command: commandLine(pwa, ["site", "launch", "--direct-launch"]), status: nil, output: error.localizedDescription) }
            log("  done")
        }
    }

    /// Step 5: today's date on the app file's icon, and its starter (the app file opens through Calendar Desk).
    func finish() throws {
        let name = CalendarSetup.appName
        step(5, "putting today's date on the icon")
        if dryRun {
            let d = DateIcon.parts(for: now())
            log("  draws \(d.weekday) \(d.day) into \(Config.appsDir.path)/\(name).app/Contents/Resources/app.icns")
        } else { log("  " + (try DateIcon.updateCalendarAppIcon())); Engine.applyStarter() }   // the new app file opens through Calendar Desk
        log(dryRun ? "Dry run finished: nothing was changed." : "Done. Sign in to Google in the \"\(name)\" window once.")
    }
}
