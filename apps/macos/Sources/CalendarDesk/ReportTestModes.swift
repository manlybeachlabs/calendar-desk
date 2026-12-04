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
        out.append("the question shows \(Int(ReportFlow.crashPromptDelay)) s after start, also over Welcome")
        try? FileManager.default.removeItem(at: dir)
        return out.joined(separator: "\n")
    }

    /// A made-up Mac, the same on every machine.
    static func sampleFacts() -> ReportFacts {
        var f = ReportFacts()
        f.version = "0.3.1"; f.build = "301"; f.osVersion = "15.1.1 (24B91)"; f.system = "macOS 15.1.1 (24B91)"; f.chip = "Apple M2"; f.arch = "arm64"
        f.translated = false; f.freeGB = 12.3; f.setupStage = "finished"; f.webTool = "firefoxpwa 2.12.5"; f.engine = "Firefox 140.0.2"
        return f
    }
    static func sampleContent(_ trigger: ReportTrigger, appLog: String = "2026-12-04T07:30:00Z started\n") -> ReportContent {
        var i = ReportBuilder.Inputs(trigger: trigger, facts: sampleFacts())
        i.appLog = appLog; i.setupLog = "2026-12-04 14:30:00 setup start (version 0.3.1)\n"
        return ReportBuilder.build(i)
    }

    // MARK: fixtures of shared/tests/fixtures/report-form-*.json (field names: see shared/tests/report_reference.py)

    private static func logText(_ fx: [String: Any], _ key: String) -> String? {
        if let l = fx[key] as? [String] { return l.map { $0 + "\n" }.joined() }
        if let g = fx[key + "_generate"] as? [String: Any], let t = g["template"] as? String, let n = (g["count"] as? NSNumber)?.intValue {
            return (1...max(1, n)).filter { $0 <= n }.map { t.replacingOccurrences(of: "{n}", with: String($0)) + "\n" }.joined()
        }
        return nil
    }

    /// The content, the answers and the note of a fixture (the reference's scenario, built with the app's code).
    static func fromFixture(_ path: String) -> (ReportContent, ReportBuilder.Answers)? {
        guard let d = FileManager.default.contents(atPath: path), let fx = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return nil }
        let fa = fx["facts"] as? [String: Any] ?? [:], ab = fx["about"] as? [String: Any] ?? [:], li = fx["literals"] as? [String: Any] ?? [:]
        var f = ReportFacts()
        f.version = fa["version"] as? String ?? ""; f.build = fa["build"] as? String ?? ""; f.os = fa["os"] as? String ?? "macos"
        f.osVersion = fa["os_version"] as? String ?? ""; f.arch = fa["arch"] as? String ?? ""
        f.translated = (fa["translated"] as? NSNumber).map { $0.boolValue }; f.freeGB = (fa["free_gb"] as? NSNumber).map { $0.doubleValue }
        f.system = fa["system"] as? String ?? ""; f.chip = fa["chip"] as? String ?? ""
        f.setupStage = ab["setup_stage"] as? String ?? ""; f.webTool = ab["web_tool"] as? String ?? ""; f.engine = ab["engine"] as? String ?? ""
        let lit = ScrubLiterals(titles: li["titles"] as? [String] ?? [], fullName: li["name"] as? String ?? "", computerName: li["computer"] as? String ?? "", account: li["account"] as? String ?? "")
        var issues: [ReportIssue] = []
        for i in fx["issues"] as? [[String: Any]] ?? [] {
            issues.append(ReportIssue(code: i["code"] as? String ?? "", title: i["title"] as? String ?? "", detail: i["detail"] as? String,
                                      answer: (i["confirmed"] as? NSNumber).map { $0.boolValue }))
        }
        let ticked = fx["ticked"] as? [String]
        var c = ReportContent(trigger: ReportTrigger(rawValue: fx["trigger"] as? String ?? "menu") ?? .menu, facts: f, stage: fx["stage"] as? String ?? "", step: fx["step"] as? String ?? "",
                              issues: issues, files: [], literals: lit)
        c.files = ReportBuilder.makeFiles(about: ReportBuilder.aboutText(f), setupLog: logText(fx, "setup_log"), appLog: logText(fx, "app_log"), ticked: ticked, literals: lit)
        var a = ReportBuilder.Answers(); a.issues = issues.map { $0.answer }; a.note = fx["note"] as? String ?? ""; a.email = fx["email"] as? String ?? ""
        a.ticked = c.files.map { $0.ticked }
        // as the form does when it opens: the body fitted with the note and email still empty and room kept free for them
        var open = a; open.note = ""; open.email = ""
        c.files = ReportBuilder.fitBody(c, open, reserve: ReportLimits.noteReserve)
        a.challenge = "v1.16.1764838800000." + String(repeating: "0", count: 32) + "." + String(repeating: "0", count: 64); a.nonce = "121421"
        return (c, a)
    }

    /// `--report-payload <fixture>`: the JSON body. `--report-text <fixture>`: rows, copy text and addresses, as the reference's golden .txt.
    static func fixture(_ a: [String], text: Bool) -> String {
        guard let (c, ans) = fromFixture(a.first ?? "") else { return "?? no fixture" }
        let p = ReportBuilder.payload(c, ans)
        if !text { return p.json }
        let files = p.files
        return ReportBuilder.rowsText(files) + "---\n" + ReportBuilder.reportText(c, note: ans.note, files: files) + "---\nproblem " + ReportBuilder.issueURL(files)
            + "\nfeedback " + ReportBuilder.feedbackURL(files) + "\n"
    }

    /// `--report-scrub-literals <file>`: a file with `#title:`, `#name:`, `#computer:`, `#account:` (also `#known:`, `#user:`, `#home:`) header lines;
    /// prints the scrubbed body, `---` and the counts (`--text-only`: only the body, as report-filter.txt).
    static func scrubLiterals(_ a: [String]) -> String {
        let raw = (try? String(contentsOfFile: a.first ?? "", encoding: .utf8)) ?? ""
        var lit = ScrubLiterals(), body: [String] = []
        for l in raw.components(separatedBy: "\n") {
            if let r = l.range(of: #"^#(title|known|name|computer|account|user|home): "#, options: .regularExpression) {
                let key = String(l[l.index(after: l.startIndex)..<l.index(r.upperBound, offsetBy: -2)]), v = String(l[r.upperBound...])
                switch key { case "title", "known": lit.titles.append(v); case "name": lit.fullName = v; case "computer": lit.computerName = v; case "account", "user": lit.account = v; default: break }
            } else { body.append(l) }
        }
        var joined = body.joined(separator: "\n"); while joined.hasSuffix("\n") { joined.removeLast() }
        let r = Scrubber.scrub(joined, lit)
        return a.contains("--text-only") ? r.text + "\n" : r.text + "\n---\n" + r.removed.json + "\n"
    }

    /// `--report-send [note] [email]`: the sample report sent to NEXTCAL_REPORT_URL (a fake server); prints the line the form would show.
    static func send(_ a: [String]) -> String {
        let c = sampleContent(.menu)
        var ans = ReportBuilder.Answers(); ans.issues = c.issues.map { $0.answer }; ans.note = a.first ?? ""; ans.email = a.count > 1 ? a[1] : ""
        ans.ticked = c.files.map { _ in true }
        let o = ReportService.sendAndWait(c, ans)
        return o.line + (o.sent ? "\ncopy id: \(o.id ?? "")" : "\nTry Again")
    }

    /// `--report-limits`: a 40 000-line log through the limits.
    static func limits() -> String {
        let log = (1...40_000).map { "line \($0) " + String(repeating: "word ", count: 12) }.joined(separator: "\n") + "\n"
        var i = ReportBuilder.Inputs(trigger: .menu, facts: sampleFacts()); i.appLog = log; i.setupLog = log
        let c = ReportBuilder.build(i)
        var ans = ReportBuilder.Answers(); ans.ticked = c.files.map { _ in true }
        let p = ReportBuilder.payload(c, ans)
        var out = c.files.map { "\($0.name): \(ReportBuilder.sizeText($0.bytes)); \($0.removedLine)" }
        out.append("body bytes <= 1000000: \(p.json.utf8.count <= ReportLimits.bodyBytes)")
        out.append("files in body: \(p.files.count); each <= 262144 bytes: \(p.files.allSatisfy { $0.bytes <= ReportLimits.fileBytes })")
        out.append("newest line kept: \(p.files.first { $0.name == "app.log" }?.text.contains("line 40000 ") ?? false)")
        return out.joined(separator: "\n")
    }
}
