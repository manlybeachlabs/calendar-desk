import Cocoa

// MARK: - Report a Problem… / Send Feedback…: what the app collects when the form opens (docs/spec-report-form.md, sections 2, 3 and 5)
// Nothing here sends anything. The content is built by ReportModel.swift (pure); the form is ReportWindow.swift.

enum ProblemReport {
    // MARK: Facts of this Mac

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buf = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return nil }
        return String(cString: buf)
    }
    /// `15.1.1 (24B91)`.
    static func osVersion() -> String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        let build = sysctlString("kern.osversion").map { " (\($0))" } ?? ""
        return "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)\(build)"
    }
    static func chip() -> String { sysctlString("machdep.cpu.brand_string") ?? "unknown chip" }
    static func machine() -> String {
        var u = utsname(); uname(&u)
        return withUnsafePointer(to: &u.machine) { $0.withMemoryRebound(to: CChar.self, capacity: 256) { String(cString: $0) } }
    }
    /// Free space of the home volume in GB (bytes / 10^9), one decimal; nil when unknown.
    static func freeGB() -> Double? {
        guard let b = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage else { return nil }
        return (Double(b) / 1e8).rounded() / 10
    }
    static func infoValue(_ key: String) -> String? { Bundle.main.infoDictionary?[key] as? String }
    static var version: String { infoValue("CFBundleShortVersionString") ?? "0.0.0" }

    /// `firefoxpwa --version` (reads the tool, starts nothing else); nil: not installed.
    static func webAppToolVersion() -> String? {
        guard let bin = firefoxPWAPath(), FileManager.default.isExecutableFile(atPath: bin) else { return nil }
        let p = Process(); p.executableURL = URL(fileURLWithPath: bin); p.arguments = ["--version"]
        let pipe = Pipe(); p.standardOutput = pipe; p.standardError = pipe
        guard (try? p.run()) != nil else { return "unknown version" }   // there, but would not start: not "not installed"
        let deadline = Date().addingTimeInterval(5)
        while p.isRunning, Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if p.isRunning { p.terminate(); return "unknown version" }
        let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let line = out.split(whereSeparator: \.isNewline).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        return line.isEmpty ? "unknown version" : line
    }
    /// The Firefox runtime's version, read from its Info.plist; nil: not installed.
    static func engineVersion() -> String? {
        for app in [Config.engineApp, Requirements.runtimeApp] {
            let plist = app.appendingPathComponent("Contents/Info.plist")
            if let d = NSDictionary(contentsOf: plist), let v = d["CFBundleShortVersionString"] as? String, !v.isEmpty { return v }
            if FileManager.default.fileExists(atPath: app.path) { return "unknown version" }
        }
        return nil
    }

    // MARK: Setup state of this run

    /// The last failed setup step (this run of the app).
    private static let failureLock = NSLock()
    private static var _lastSetupFailure: SetupStepFailure?
    static var lastSetupFailure: SetupStepFailure? { failureLock.lock(); defer { failureLock.unlock() }; return _lastSetupFailure }
    static func setSetupFailure(_ f: SetupStepFailure) { failureLock.lock(); _lastSetupFailure = f; failureLock.unlock() }
    /// Setup worked later: the report no longer blames the old failure.
    static func clearSetupFailure() {
        let work = { failureLock.lock(); _lastSetupFailure = nil; failureLock.unlock() }
        if Thread.isMainThread || !mainLoopRuns { work() } else { DispatchQueue.main.async(execute: work) }
    }
    /// True once the app's main loop runs (set at launch): the background work then hands its records over to the main thread.
    static var mainLoopRuns = false
    /// Set by the Welcome window: the stage it shows now, nil when it is closed.
    static var welcomeStage: () -> String? = { nil }

    /// `welcome` while setup has not finished, otherwise `running` (a setup error's form says `setup`, see ReportBuilder).
    static func stageWord() -> String {
        if let s = welcomeStage(), s != WelcomeStage.done.rawValue { return "welcome" }
        return "running"
    }
    /// "Setup stage:" of about.txt: the failed step's error line, or `welcome`, or `finished`.
    static func setupLine() -> String {
        if let f = lastSetupFailure { return f.step.errorLine }
        if let s = welcomeStage(), s != WelcomeStage.done.rawValue { return "welcome" }
        return "finished"
    }

    static var logFile: URL {
        Config.envPath("NEXTCAL_FAKE_REPORT_LOG") ?? Config.dir.appendingPathComponent("manly-calendar.log")
    }
    /// Meeting titles the app holds (for the scrubber), when the menu bar part is there. Reads app data: main thread only.
    static var knownTitles: () -> [String] = { [] }

    // MARK: Collecting

    /// The last `n` lines of a file (reads only its end), as one text with a final line break; nil when there is no such file.
    static func tail(of url: URL, lines n: Int) -> String? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        let size = (try? h.seekToEnd()) ?? 0
        var chunk: UInt64 = 64 * 1024
        var text = ""
        while true {
            let from = size > chunk ? size - chunk : 0
            try? h.seek(toOffset: from)
            text = String(decoding: h.readDataToEndOfFile(), as: UTF8.self)
            let count = text.split(separator: "\n", omittingEmptySubsequences: true).count
            if from == 0 || count > n { break }
            chunk *= 4
        }
        let l = text.split(separator: "\n", omittingEmptySubsequences: true).suffix(n)
        return l.isEmpty ? nil : l.joined(separator: "\n") + "\n"
    }

    /// The raw inputs of a report on this Mac now. Blocking (it runs `firefoxpwa --version`): call it off the main thread,
    /// with the literals taken on the main thread.
    /// What the Welcome window and the app say right now (read on the main thread).
    struct UIState { var stage: String, setupLine: String, crashFound: Bool }

    static func collect(trigger: ReportTrigger, literals: ScrubLiterals, ui: UIState) -> ReportContent {
        var f = ReportFacts()
        f.version = version; f.build = infoValue("CFBundleVersion") ?? "unknown"
        f.osVersion = osVersion(); f.system = "macOS " + f.osVersion; f.chip = chip(); f.arch = machine()
        f.translated = NativeArch.isTranslated; f.freeGB = freeGB()
        f.setupStage = ui.setupLine
        f.webTool = webAppToolVersion() ?? "not installed"; f.engine = engineVersion().map { "Firefox " + $0 } ?? "not installed"
        var i = ReportBuilder.Inputs(trigger: trigger, facts: f, stage: ui.stage)
        if let fail = lastSetupFailure {
            i.failure = (fail.step.rawValue, fail.command, fail.status.map(Int.init)); i.failureLine = fail.step.errorLine
        } else if trigger == .error { i.failureLine = Strings.errorOpen }
        i.crashFound = ui.crashFound
        i.setupLog = try? String(contentsOf: SetupLog.file, encoding: .utf8)
        i.appLog = tail(of: logFile, lines: 200)
        i.literals = literals
        return ReportBuilder.build(i)
    }
}

// MARK: - The setup log (section 3): one line per command, before and after, scrubbed

enum SetupLog {
    static var file: URL { ProblemReport.logFile.deletingLastPathComponent().appendingPathComponent("setup.log") }
    private static let lock = NSLock()
    private static func stamp() -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm:ss"; return f.string(from: now())
    }
    private static func append(_ text: String) {
        lock.lock(); defer { lock.unlock() }
        let line = stamp() + " " + Scrubber.line(text) + "\n"
        Config.ensureDir()
        if let h = try? FileHandle(forWritingTo: file) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() }
        else { FileManager.default.createFile(atPath: file.path, contents: Data(line.utf8), attributes: [.posixPermissions: 0o600]) }
    }
    /// A new setup run: the old setup.log is replaced.
    static func start() {
        lock.lock(); try? FileManager.default.removeItem(at: file); lock.unlock()
        append("setup start (version \(ProblemReport.version))")
    }
    static func run(step: SetupStep, command: String) { append("run step=\(step.rawValue) command=\"\(command)\"") }
    static func done(step: SetupStep, status: Int32?, output: String) {
        let last = output.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.suffix(5)
        append("done step=\(step.rawValue) exit=\(status.map(String.init) ?? "none") output: " + last.joined(separator: " | "))
    }
    static func failed(_ line: String) { append(line) }
    static func finished() { append("setup finished") }
}

// MARK: - After a crash (section 5): the marker `running` in the settings folder

enum CrashMarker {
    /// Set at the GUI's start: the marker of the last run was still there.
    static var foundAtStart = false
    static func file(_ dir: URL) -> URL { dir.appendingPathComponent("running") }
    /// The start: is the old marker there? Then write the new one (pid and time). Returns whether the old one was there.
    @discardableResult
    static func start(in dir: URL = Config.dir) -> Bool {
        let was = FileManager.default.fileExists(atPath: file(dir).path)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        try? Data("pid \(getpid()) \(f.string(from: Date()))\n".utf8).write(to: file(dir), options: .atomic)
        return was
    }
    /// A clean quit removes it.
    static func cleanQuit(in dir: URL = Config.dir) { try? FileManager.default.removeItem(at: file(dir)) }
}
