import Foundation

// MARK: - Command-line test modes of the report form (see the header of main.swift)
// None of them reads or writes the real crash marker; they never open a window.

enum ReportTestModes {
    private static func value(_ flag: String, _ a: [String]) -> String? { a.firstIndex(of: flag).flatMap { $0 + 1 < a.count ? a[$0 + 1] : nil } }
    private static func values(_ flag: String, _ a: [String]) -> [String] { a.indices.filter { a[$0] == flag && $0 + 1 < a.count }.map { a[$0 + 1] } }

    /// `--report-scrub <file> [--out <file>] [--title T]… [--name N] [--host H] [--user U]`: the file's text scrubbed; prints the counts.
    static func scrub(_ a: [String]) -> String {
        let text = (try? String(contentsOfFile: a.first ?? "", encoding: .utf8)) ?? ""
        let lit = ScrubLiterals(titles: values("--title", a), fullName: value("--name", a) ?? "", computerName: value("--host", a) ?? "", account: value("--user", a) ?? "")
        let r = Scrubber.scrub(text, lit)
        if let out = value("--out", a) { try? Data(r.text.utf8).write(to: URL(fileURLWithPath: out)) }
        return r.removed.json
    }

    /// `--report-pow`: the test vector and a difficulty-8 challenge solved and checked.
    static func pow() -> String {
        let vector = "v1.16.1764838800000." + String(repeating: "0", count: 32) + "." + String(repeating: "0", count: 64)
        let n = ReportBuilder.solve(challenge: vector, difficulty: 16)
        let c8 = "v1.8.1764838800000." + String(repeating: "ab", count: 16) + "." + String(repeating: "cd", count: 32)
        let n8 = ReportBuilder.solve(challenge: c8, difficulty: 8)
        let ok8 = n8.map { ReportBuilder.powOK(challenge: c8, nonce: String($0), difficulty: 8) } ?? false
        let bad = ReportBuilder.checkChallenge("v1.8.17648388000.x", answered: 8) == nil
        let big = ReportBuilder.checkChallenge("v1.40.1764838800000." + String(repeating: "0", count: 32) + "." + String(repeating: "0", count: 64), answered: 8) == nil
        return ["vector nonce: \(n.map(String.init) ?? "none")", "difficulty 8 solved and checked: \(ok8)", "bad challenge refused: \(bad)", "difficulty above 32 refused: \(big)",
                "difficulty from the name: \(ReportBuilder.checkChallenge(vector, answered: 4).map(String.init) ?? "none")"].joined(separator: "\n")
    }

    /// `--report-crash-marker <folder>`: the same code the app runs at start and quit, with no window.
    static func crashMarker(_ a: [String]) -> String {
        let dir = URL(fileURLWithPath: a.first ?? NSTemporaryDirectory()).appendingPathComponent("crash-marker-test")
        try? FileManager.default.removeItem(at: dir)
        func marker() -> String { FileManager.default.fileExists(atPath: CrashMarker.file(dir).path) ? "present" : "missing" }
        var out: [String] = []
        out.append("first start: marker \(marker()); prompt: \(CrashMarker.start(in: dir) ? "yes" : "no"); after start: marker \(marker())")
        out.append("clean quit: marker removed -> \({ CrashMarker.cleanQuit(in: dir); return marker() }())")
        out.append("start after a clean quit: prompt: \(CrashMarker.start(in: dir) ? "yes" : "no"); marker \(marker())")
        out.append("start after a crash (no clean quit): prompt: \(CrashMarker.start(in: dir) ? "yes" : "no"); new marker \(marker())")
        out.append("start again after the crash was answered by a clean quit: prompt: \({ CrashMarker.cleanQuit(in: dir); return CrashMarker.start(in: dir) ? "yes" : "no" }())")
        try? FileManager.default.removeItem(at: dir)
        return out.joined(separator: "\n")
    }

    /// A made-up Mac, the same on every machine.
    static func sampleFacts() -> ReportFacts {
        var f = ReportFacts()
        f.version = "0.3.1"; f.build = "301"; f.osVersion = "15.1.1 (24B91)"; f.chip = "Apple M2"; f.arch = "arm64"
        f.translated = false; f.freeGB = 12.3; f.stage = "running"; f.setupLine = "finished"; f.webAppTool = "firefoxpwa 2.12.5"; f.engineVersion = "140.0.2"
        return f
    }
    static func sampleContent(_ trigger: ReportTrigger, appLog: String = "2026-12-04T07:30:00Z started\n") -> ReportContent {
        var i = ReportBuilder.Inputs(trigger: trigger, facts: sampleFacts())
        i.appLog = appLog; i.setupLog = "2026-12-04 14:30:00 setup start (version 0.3.1)\n"
        return ReportBuilder.build(i)
    }

    /// `--report-send [note] [email]`: the sample report sent to NEXTCAL_REPORT_URL (a fake server); prints the line the form would show.
    static func send(_ a: [String]) -> String {
        let c = sampleContent(.menu)
        let ans = ReportBuilder.Answers(issues: c.issues.map { $0.answer }, note: a.first ?? "", email: a.count > 1 ? a[1] : "", ticked: c.files.map { _ in true })
        let o = ReportService.sendAndWait(c, ans)
        return o.line + (o.sent ? "\ncopy id: \(o.id ?? "")" : "\nTry Again")
    }

    /// `--report-limits`: a 40 000-line log through the limits.
    static func limits() -> String {
        let log = (1...40_000).map { "line \($0) " + String(repeating: "word ", count: 12) }.joined(separator: "\n") + "\n"
        var i = ReportBuilder.Inputs(trigger: .menu, facts: sampleFacts()); i.appLog = log; i.setupLog = log
        let c = ReportBuilder.build(i)
        let ans = ReportBuilder.Answers(issues: c.issues.map { $0.answer }, note: "", email: "", ticked: c.files.map { _ in true })
        let p = ReportBuilder.payload(c, ans)
        var out = c.files.map { "\($0.name): \(ReportBuilder.sizeText($0.bytes)); \($0.removedLine)" }
        out.append("body bytes <= 1000000: \(p.json.utf8.count <= ReportLimits.bodyBytes)")
        out.append("files in body: \(p.files.count); each <= 262144 bytes: \(p.files.allSatisfy { $0.bytes <= ReportLimits.fileBytes })")
        out.append("newest line kept: \(p.files.first { $0.name == "app.log" }?.text.contains("line 40000 ") ?? false)")
        return out.joined(separator: "\n")
    }
}
