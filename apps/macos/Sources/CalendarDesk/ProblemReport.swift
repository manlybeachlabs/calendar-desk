import Cocoa

// MARK: - Report a Problem…: the filter, the report text and the GitHub issue address (docs/spec-report-problem.md)
// All pure (the facts come in as values). shared/tests/report_reference.py is the contract: the output must be byte for byte the same.
// Nothing here sends anything; the person chooses what happens to the text (ReportWindow.swift).

enum ReportFilter {
    private static func regex(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern)
    }
    private static func sub(_ re: NSRegularExpression, _ text: String, _ template: String) -> String {
        re.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: template)
    }
    private static func sub(_ re: NSRegularExpression, _ text: String, _ make: (NSTextCheckingResult, NSString) -> String) -> String {
        let ns = text as NSString
        var out = "", last = 0
        for m in re.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: last, length: m.range.location - last)) + make(m, ns)
            last = m.range.location + m.range.length
        }
        return out + ns.substring(from: last)
    }

    private static let windowsUser = regex(#"(?i)\b[A-Z]:[\\/]Users[\\/][^\\/\s"']+"#)
    private static let macUser = regex(#"/Users/(?!Shared\b)[^/\s"']+"#)
    private static let linuxUser = regex(#"/home/[^/\s"']+"#)
    private static let dataURL = regex(#"data:[A-Za-z0-9.+/-]+;base64,[A-Za-z0-9+/=]+"#)
    private static let webAddress = regex(#"(?i)\b(https?|wss?)://([A-Za-z0-9.-]+(:\d+)?)(/[^\s"'<>)]*)?"#)
    private static let email = regex(#"[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}"#)
    private static let secret = regex(#"(?i)\b(cookie|set-cookie|authorization|token|access_token|refresh_token|id_token|api[_-]?key|private[_-]?key|secret[_-]?key|client_secret|secret|password|passwd|sid|hsid|ssid|apisid|sapisid|nid|__Secure-[A-Za-z0-9-]*)(\s*[:=]\s*)(Bearer\s+\S+|"[^"]*"|'[^']*'|[^\s;,&]+)"#)
    private static let bearer = regex(#"(?i)\bBearer\s+[A-Za-z0-9._~+/=-]+"#)
    private static let titled = regex(#"(?i)\b(title|summary|subject|event)(\s*[:=]\s*)("[^"]*"|'[^']*')"#)
    private static let calendarLine = regex(#"(?imd)^(SUMMARY|DESCRIPTION|LOCATION|ATTENDEE|ORGANIZER)\b[^\n]*$"#)
    private static let longRun = regex(#"\b[A-Za-z0-9_-]{32,}\b"#)

    static func apply(_ input: String, home: String?, user: String?, known: [String]) -> String {
        var text = input
        for k in known where !k.isEmpty {
            text = sub(regex("(?i)" + NSRegularExpression.escapedPattern(for: k)), text, "<meeting>")
        }
        text = sub(windowsUser, text, "~")
        if let h = home, !h.isEmpty {
            for v in [h, h.replacingOccurrences(of: "\\", with: "/"), h.replacingOccurrences(of: "/", with: "\\")] { text = text.replacingOccurrences(of: v, with: "~") }
        }
        text = sub(macUser, text, "~")
        text = sub(linuxUser, text, "~")
        text = sub(dataURL, text, "data:…")
        text = sub(webAddress, text) { m, ns in
            let path = m.range(at: 4)
            if path.location == NSNotFound || ns.substring(with: path) == "/" { return ns.substring(with: m.range) }
            return ns.substring(with: m.range(at: 1)) + "://" + ns.substring(with: m.range(at: 2)) + "/…"
        }
        text = sub(email, text, "<email>")
        text = sub(secret, text, "$1$2<hidden>")
        text = sub(bearer, text, "Bearer <hidden>")
        text = sub(titled, text, "$1$2<hidden>")
        text = sub(calendarLine, text, "$1:<hidden>")
        text = sub(longRun, text, "<hidden>")
        if let u = user, u.unicodeScalars.count >= 3 {
            text = sub(regex(#"(?i)\b"# + NSRegularExpression.escapedPattern(for: u) + #"\b"#), text, "<user>")
        }
        return text
    }

    /// The fixture of the tests: `#home:`, `#user:`, `#known:` lines, then the log text.
    static func parseFixture(_ text: String) -> (home: String?, user: String?, known: [String], body: String) {
        var home: String?, user: String?, known: [String] = [], body: [String] = []
        for l in text.components(separatedBy: "\n") {
            if l.hasPrefix("#home: ") { home = String(l.dropFirst(7)) }
            else if l.hasPrefix("#user: ") { user = String(l.dropFirst(7)) }
            else if l.hasPrefix("#known: ") { known.append(String(l.dropFirst(8))) }
            else { body.append(l) }
        }
        var joined = body.joined(separator: "\n")
        while joined.hasSuffix("\n") { joined.removeLast() }
        return (home, user, known, joined)
    }
}

/// What the report says about this Mac and the app.
struct ReportFacts {
    var version: String, build: String, system: String, chip: String, translated: String
    var freeBytes: Int64, stage: String, time: String
    var step: String? = nil       // the failed setup step's id (profile, site, …), when one failed
    var arch: String = "arm64"    // arm64 | x64
}

enum ProblemReport {
    static func gb(_ n: Int64) -> String { String(format: "%.1f GB", Double(n) / 1e9) }

    /// The text the person sees, copies and sends: the facts, then the last 60 (filtered) log lines.
    static func text(_ f: ReportFacts, log: [String]) -> String {
        (["Calendar Desk problem report",
          "(Private details are removed: email addresses, meeting titles and links, cookies, tokens, keys and your user name.)", "",
          "App: Calendar Desk \(f.version) (build \(f.build))", "System: " + f.system, "Chip: " + f.chip,
          "Runs translated: " + f.translated, "Free disk space: " + gb(f.freeBytes), "Setup stage: " + f.stage, "Time: " + f.time, "",
          "Last log lines:"] + log.suffix(60)).joined(separator: "\n")
    }

    private static func cap(_ s: String, _ n: Int = 120) -> String {
        let u = Array(s.unicodeScalars)
        return u.count <= n ? s : String(String.UnicodeScalarView(u[0..<(n - 1)])) + "…"
    }
    private static let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
    private static func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: unreserved) ?? "" }
    static let issueBase = "https://github.com/manlybeachlabs/calendar-desk/issues/new"

    /// `Problem: <stage>` (`Problem report` with no stage), at most 120 characters.
    static func title(_ f: ReportFacts) -> String { cap(f.stage.isEmpty ? "Problem report" : "Problem: " + f.stage) }

    /// The six short facts (each at most 120 characters).
    static func shortFacts(_ f: ReportFacts) -> [String] {
        ["App: Calendar Desk \(f.version) (build \(f.build))", "System: " + f.system, "Chip: " + f.chip,
         "Runs translated: " + f.translated, "Free disk space: " + gb(f.freeBytes), "Setup stage: " + f.stage].map { cap($0) }
    }

    /// The issue address: title and the short facts, never the log lines; over 1900 characters it drops the facts.
    static func issueURL(_ f: ReportFacts) -> String {
        let head = "**What happened?**\n(Describe what you did and what you saw.)\n\n"
        let tail = "\nThe full report is on your clipboard: paste it below.\n\n"
        let body = head + "**Details**\n" + shortFacts(f).joined(separator: "\n") + "\n" + tail
        let u = issueBase + "?title=" + enc(title(f)) + "&body=" + enc(body)
        if u.count > 1900 { return issueBase + "?title=" + enc(title(f)) + "&body=" + enc(head + String(tail.drop(while: { $0 == "\n" }))) }
        return u
    }


    // MARK: Facts of this Mac

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buf = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return nil }
        return String(cString: buf)
    }

    static func systemText() -> String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        let build = sysctlString("kern.osversion").map { " (\($0))" } ?? ""
        return "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)\(build)"
    }
    static func chipText() -> String {
        (sysctlString("machdep.cpu.brand_string") ?? "unknown chip") + " (\(machine()))"
    }
    static func machine() -> String {
        var u = utsname(); uname(&u)
        return withUnsafePointer(to: &u.machine) { $0.withMemoryRebound(to: CChar.self, capacity: 256) { String(cString: $0) } }
    }
    static func freeBytes() -> Int64 {
        (try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage) ?? 0
    }
    static func timeText(_ d: Date = Date()) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm xxx"; return f.string(from: d)
    }

    /// The last failed setup step (this run of the app), for "Setup stage".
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

    static func stageText() -> String {
        if let f = lastSetupFailure { return f.stageText }
        if let s = welcomeStage(), s != WelcomeStage.done.rawValue { return "Welcome window, stage \(s)" }
        return "finished"
    }

    static var logFile: URL {
        Config.envPath("NEXTCAL_FAKE_REPORT_LOG") ?? Config.dir.appendingPathComponent("manly-calendar.log")
    }
    /// Meeting titles the app holds (for the filter), when the menu bar part is there.
    static var knownTitles: () -> [String] = { [] }

    static func currentFacts() -> ReportFacts {
        let info = Bundle.main.infoDictionary
        return ReportFacts(version: info?["CFBundleShortVersionString"] as? String ?? "0.0.0", build: info?["CFBundleVersion"] as? String ?? "unknown",
                           system: systemText(), chip: chipText(), translated: NativeArch.isTranslated ? "yes (Rosetta)" : "no",
                           freeBytes: freeBytes(), stage: stageText(), time: timeText(),
                           step: lastSetupFailure?.step.rawValue, arch: machine() == "x86_64" ? "x64" : "arm64")
    }

    /// The whole report for this Mac now: facts and the filtered last log lines.
    static func current() -> (facts: ReportFacts, text: String, log: [String]) {
        let facts = currentFacts()
        let raw = (try? String(contentsOf: logFile, encoding: .utf8)) ?? ""
        let lines = raw.components(separatedBy: "\n").filter { !$0.isEmpty }.suffix(60).joined(separator: "\n")
        let filtered = ReportFilter.apply(lines, home: NSHomeDirectory(), user: NSUserName(), known: [NSFullUserName()] + knownTitles())
        let log = filtered.components(separatedBy: "\n").filter { !$0.isEmpty }
        return (facts, text(facts, log: log), log)
    }

    // MARK: Test modes

    /// `--report-filter <fixture>`: the fixture through the filter.
    static func filterMode(_ path: String) -> String {
        let p = ReportFilter.parseFixture((try? String(contentsOfFile: path, encoding: .utf8)) ?? "")
        return ReportFilter.apply(p.body, home: p.home, user: p.user, known: p.known)
    }
    /// `--report-sample <fixture>`: a report and three addresses from fixed facts (the same as report_reference.py).
    static func sampleMode(_ path: String) -> String {
        let filtered = filterMode(path)
        let f = ReportFacts(version: "0.3.1", build: "301", system: "macOS 15.1.1 (24B91)", chip: "Apple M2 (arm64)", translated: "no", freeBytes: 12345678901,
                            stage: "Couldn't install the Calendar Desk window (firefoxpwa site install, exit status 1)", time: "2026-12-04 14:30 +07:00")
        var long = f; long.stage = String(repeating: "S", count: 3000); long.system = "Ünïcode système 🚀"
        var empty = f; empty.stage = ""; empty.freeBytes = 0
        return text(f, log: filtered.components(separatedBy: "\n")) + "\n---\n" + issueURL(f) + "\n---\n" + issueURL(long) + "\n---\n" + issueURL(empty)
    }
}

/// `--report-send-check <fixture> [note] [email]`: the fixed-facts report, its log from the fixture (filtered), sent to NEXTCAL_REPORT_URL;
/// prints the line the window would show and whether Copy and Open GitHub Issue… are the way on.
func reportSendCheck(_ args: [String]) -> String {
    let path = args.first ?? ""
    let p = ReportFilter.parseFixture((try? String(contentsOfFile: path, encoding: .utf8)) ?? "")
    let log = ReportFilter.apply(p.body, home: p.home, user: p.user, known: p.known).components(separatedBy: "\n")
    let f = ReportFacts(version: "0.3.1", build: "301", system: "macOS 15.1.1 (24B91)", chip: "Apple M2 (arm64)", translated: "no", freeBytes: 12345678901,
                        stage: "Couldn't install the Calendar Desk window (firefoxpwa site install, exit status 1)", time: "2026-12-04 14:30 +07:00", step: "site")
    let note = args.count > 1 ? args[1] : "", email = args.count > 2 ? args[2] : ""
    return ReportService.sendAndWait(ReportPayload.json(f, log: log, note: note, email: email)).line
}
