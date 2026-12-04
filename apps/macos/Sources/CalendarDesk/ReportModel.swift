import Foundation
import CryptoKit

// MARK: - The report form's content: facts, issues, files, the report text, the payload and the limits (docs/spec-report-form.md)
// All pure (the facts come in as values), so the test modes and the window use the same code.
// shared/tests/report_reference.py is the contract: the output must be the same.

enum ReportTrigger: String { case error, menu, afterCrash = "after-crash", feedback }

/// What the report says about this Mac and the app (section 2, "Facts"), as the about.txt and the payload take it.
struct ReportFacts {
    var version = "0.0.0", build = "unknown", os = "macos", osVersion = "unknown", arch = "arm64"
    var system = "macOS unknown", chip = "unknown chip"     // about.txt: "System:" and "Chip:" (chip without the arch)
    var translated: Bool? = nil
    var freeGB: Double? = nil
    var setupStage = "finished"          // about.txt: "Setup stage:"
    var webTool = "not installed"        // firefoxpwa --version
    var engine = "not installed"         // the Firefox runtime's version
}

struct ReportIssue {
    var code: String, title: String, detail: String? = nil
    var answer: Bool? = true   // confirmed: true yes, false no, nil not sure
}

struct ReportFile {
    var name: String, kind: String, text: String, removed: Removed
    var omittedLines = 0
    var ticked = true
    var bytes: Int { text.utf8.count }
    /// `removed: 2 emails, 1 name`, or `nothing to remove`, then `; <n> oldest lines left out to fit`.
    var removedLine: String { removed.line + (omittedLines > 0 ? "; \(omittedLines) oldest lines left out to fit" : "") }
}

/// What the form opens with.
struct ReportContent {
    var trigger: ReportTrigger
    var facts: ReportFacts
    var stage = "running", step = "none"
    var issues: [ReportIssue]
    var files: [ReportFile]
    var literals = ScrubLiterals.none
    var isFeedback: Bool { trigger == .feedback }
}

enum ReportLimits {
    static let maxFiles = 12, fileBytes = 262_144, bodyBytes = 1_000_000, appLogLines = 200
    /// Room kept free for the note and the email when the form fits the body.
    static let noteReserve = 30_000
}

enum ReportBuilder {
    // MARK: fitting to the schema

    /// Characters outside the allowed set become `replace`, runs of spaces one, trimmed, cut to the limit; empty becomes `unknown`.
    static func fit(_ s: String, allowed: (Unicode.Scalar) -> Bool, limit: Int, replace: String = " ") -> String {
        var out = ""
        for u in s.unicodeScalars { if allowed(u) { out.unicodeScalars.append(u) } else { out += replace } }
        var collapsed = "", lastSpace = false
        for ch in out { if ch == " " { if !lastSpace { collapsed.append(ch) }; lastSpace = true } else { collapsed.append(ch); lastSpace = false } }
        var t = collapsed.trimmingCharacters(in: CharacterSet(charactersIn: " "))
        if t.unicodeScalars.count > limit { t = String(String.UnicodeScalarView(t.unicodeScalars.prefix(limit))).trimmingCharacters(in: CharacterSet(charactersIn: " ")) }
        return t.isEmpty ? "unknown" : t
    }
    private static func ascii(_ u: Unicode.Scalar, _ extra: String) -> Bool { u.isASCII && (CharacterSet.alphanumerics.contains(u) || extra.unicodeScalars.contains(u)) }
    static func fitBuild(_ s: String) -> String { fit(s, allowed: { ascii($0, " ._+-") }, limit: 40) }
    static func fitArch(_ s: String) -> String { fit(s, allowed: { ascii($0, "_.-") }, limit: 16, replace: "") }
    static func fitOsVersion(_ s: String) -> String { fit(s, allowed: { $0.value >= 0x20 && $0.value != 0x7F }, limit: 80) }

    // MARK: about.txt

    static func aboutText(_ f: ReportFacts) -> String {
        let translated = f.translated == nil ? "unknown" : (f.translated! ? (f.os == "windows" ? "yes (x64 emulation on Arm)" : "yes (Rosetta)") : "no")
        let free = f.freeGB.map { String(format: "%.1f GB", $0) } ?? "unknown"
        return "App: Calendar Desk \(f.version) (build \(f.build))\nSystem: \(f.system)\nChip: \(f.chip) (\(f.arch))\nRuns translated: \(translated)\n"
            + "Free disk space: \(free)\nSetup stage: \(f.setupStage)\nWeb app tool: \(f.webTool)\nBrowser engine: \(f.engine)\n"
    }

    // MARK: lines and limits

    /// Lines with their line break kept (a last line without one stays as it is). Only `\n` separates lines.
    static func splitLines(_ text: String) -> [String] {
        var out: [String] = [], cur = ""
        for ch in text.unicodeScalars { cur.unicodeScalars.append(ch); if ch == "\n" { out.append(cur); cur = "" } }
        if !cur.isEmpty { out.append(cur) }
        return out
    }

    /// Cut to at most `limit` bytes of UTF-8; a character split at the end is dropped.
    static func cutBytes(_ s: String, _ limit: Int) -> String {
        if s.utf8.count <= limit { return s }
        var out = String.UnicodeScalarView(), n = 0
        for u in s.unicodeScalars { let c = String(u).utf8.count; if n + c > limit { break }; out.append(u); n += c }
        return String(out)
    }

    /// At most `limit` bytes: the oldest lines go first; one line over the limit is cut. Returns the text and the lines left out.
    static func limitFile(_ text: String, limit: Int = ReportLimits.fileBytes) -> (text: String, omitted: Int) {
        if text.utf8.count <= limit { return (text, 0) }
        let l = splitLines(text)
        var size = text.utf8.count, i = 0
        while size > limit, l.count - i > 1 { size -= l[i].utf8.count; i += 1 }
        return (cutBytes(l[i...].joined(), limit), i)
    }

    // MARK: building the files

    /// The counts of a report (spec: Counts in a report): the placeholders in a file's final text.
    private static let countPatterns: [(String, NSRegularExpression)] = [
        ("emails", #"\[email\]"#), ("names", #"\[(?:host|user|name|ip|mac)\]"#),
        ("names", #"(?:^|(?<=[\s"'=(:/]))~(?=[/\\\s"']|$)"#), ("paths", #"\[(?:temp|disk)\]"#),
        ("links", #"\[meeting link\]"#), ("links", #"\?\[removed\]"#),
        ("tokens", #"\[token\]"#), ("tokens", #"\[private key\]"#), ("titles", #"\[title\]"#),
    ].map { ($0.0, try! NSRegularExpression(pattern: $0.1, options: [.anchorsMatchLines])) }

    static func placeholderCounts(_ text: String) -> Removed {
        var r = Removed()
        let ns = text as NSString
        for (kind, rx) in countPatterns { r[kind] += rx.numberOfMatches(in: text, options: [], range: NSRange(location: 0, length: ns.length)) }
        return r
    }

    /// about.txt, setup.log and app.log (the last 200 lines), each scrubbed once and within its limit.
    static func makeFiles(about: String, setupLog: String?, appLog: String?, ticked: [String]?, literals: ScrubLiterals) -> [ReportFile] {
        var raw: [(String, String, String)] = [("about.txt", "diagnostic", about)]
        if let s = setupLog { raw.append(("setup.log", "setup", s)) }
        if let a = appLog { raw.append(("app.log", "app-log", splitLines(a).suffix(ReportLimits.appLogLines).joined())) }
        return raw.map { name, kind, text in
            let s = Scrubber.scrub(text, literals)
            let l = limitFile(s.text)
            return ReportFile(name: name, kind: kind, text: l.text, removed: placeholderCounts(l.text), omittedLines: l.omitted, ticked: ticked.map { $0.contains(name) } ?? true)
        }
    }

    // MARK: building the content

    struct Inputs {
        var trigger: ReportTrigger
        var facts: ReportFacts
        var stage = "running"
        var failure: (step: String, command: String, status: Int?)? = nil   // a setup step failed in this run: its id (profile, site, …)
        var failureLine: String? = nil      // the step's error line (step 1 table)
        var crashFound = false
        var setupLog: String? = nil
        var appLog: String? = nil
        var literals = ScrubLiterals.none
    }

    static let stepNames = ["profile": "create profile", "site": "install web app", "settings": "save settings", "first-start": "first start", "engine": "download engine"]

    static func build(_ i: Inputs) -> ReportContent {
        var f = i.facts
        let feedback = i.trigger == .feedback
        let failedStepID = i.failure?.step ?? (i.trigger == .error ? "unknown" : nil)
        var stage = "", step = ""
        if !feedback {
            stage = i.trigger == .error ? "setup" : i.stage
            step = failedStepID.map { stepNames[$0] ?? "unknown step" } ?? "none"
        }
        f.setupStage = i.failureLine ?? f.setupStage
        var issues: [ReportIssue] = []
        if !feedback {
            if let id = failedStepID {
                let detail = i.failure.map { "command: \($0.command), exit status \($0.status.map(String.init) ?? "none")" }
                issues.append(ReportIssue(code: "setup.\(id)_failed", title: i.failureLine ?? Strings.errorOpen, detail: detail))
            }
            if i.crashFound { issues.append(ReportIssue(code: "app.quit_unexpectedly", title: "Calendar Desk quit unexpectedly last time.")) }
            if f.translated == true { issues.append(ReportIssue(code: "system.translated", title: "Calendar Desk runs translated (Rosetta).")) }
            if let g = f.freeGB, g < 5 { issues.append(ReportIssue(code: "disk.low", title: String(format: "Only %.1f GB of disk space is free.", g))) }
            if f.webTool == "not installed" || f.engine == "not installed" { issues.append(ReportIssue(code: "engine.missing", title: "The browser engine is not installed.")) }
        }
        let ticked: [String]? = feedback ? ["about.txt"] : nil
        var c = ReportContent(trigger: i.trigger, facts: f, stage: stage, step: step, issues: issues, files: [], literals: i.literals)
        c.files = makeFiles(about: aboutText(f), setupLog: i.setupLog, appLog: i.appLog, ticked: ticked, literals: i.literals)
        c.files = fitBody(c, Answers(issues: issues.map { $0.answer }, ticked: c.files.map { $0.ticked }), reserve: ReportLimits.noteReserve)
        return c
    }

    // MARK: sizes

    /// `812 bytes`, `12 KB`, `1.2 MB`: 1 KB = 1024 bytes; under 1024 bytes in bytes, then whole KB, from 1 MB on one decimal.
    static func sizeText(_ n: Int) -> String {
        if n < 1024 { return "\(n) bytes" }
        let kb = (n + 512) / 1024
        if kb < 1024 { return "\(kb) KB" }
        return String(format: "%.1f MB", Double((n * 10 + 524_288) / 1_048_576) / 10)
    }

    // MARK: rows and the report text (Copy, Open GitHub Issue…)

    /// `[x] about.txt | 295 bytes | nothing to remove`, one row per file.
    static func rowsText(_ files: [ReportFile]) -> String {
        files.map { "[\($0.ticked ? "x" : " ")] \($0.name) | \(sizeText($0.bytes)) | \($0.removedLine)\n" }.joined()
    }

    static func answerWord(_ a: Bool?) -> String { a == nil ? "Not sure" : (a! ? "Yes" : "No") }
    private static let spaceTabNewline = CharacterSet(charactersIn: " \t\n")
    /// The note: cleaned as in section 1.0, trimmed of spaces, tabs and line breaks at both ends (not scrubbed).
    static func cleanNote(_ note: String) -> String { String(String.UnicodeScalarView(Scrubber.clean(note).trimmingCharacters(in: spaceTabNewline).unicodeScalars.prefix(4000))) }

    static func reportText(_ c: ReportContent, note: String, files: [ReportFile]? = nil) -> String {
        let files = files ?? c.files
        let about = files.first { $0.name == "about.txt" }?.text ?? aboutText(c.facts)
        var out = "Calendar Desk " + (c.isFeedback ? "feedback" : "problem report") + "\n" + about
        if !c.isFeedback {
            out += "\nWhat we noticed:\n"
            out += c.issues.isEmpty ? "- Nothing unusual found.\n" : c.issues.map { "- \($0.title) — \(answerWord($0.answer))\n" }.joined()
        }
        let n = cleanNote(note)
        out += "\nWhat happened:\n" + (n.isEmpty ? "(no note)" : n) + "\n"
        for f in files where f.ticked {
            out += "\n=== \(f.name) (\(f.removedLine)) ===\n"
            if !f.text.isEmpty { out += f.text.hasSuffix("\n") ? f.text : f.text + "\n" }
        }
        return out
    }

    // MARK: GitHub addresses

    private static let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
    static func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: unreserved) ?? "" }
    static let issueBase = "https://github.com/manlybeachlabs/calendar-desk/issues/new"
    private static func cap(_ s: String, _ n: Int = 120) -> String {
        let u = Array(s.unicodeScalars); return u.count <= n ? s : String(String.UnicodeScalarView(u[0..<(n - 1)])) + "…"
    }
    private static func aboutLines(_ files: [ReportFile]) -> [String] {
        (files.first { $0.name == "about.txt" }?.text ?? "").split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }

    /// The problem issue address (step 1 rules): the title, the first six lines of about.txt, never the log; over 1900 characters it drops the facts.
    static func issueURL(_ files: [ReportFile]) -> String {
        let about = aboutLines(files)
        let facts = Array(about.prefix(6))
        let stage = about.count > 5 ? String(about[5].dropFirst("Setup stage: ".count)) : ""
        let title = cap(stage.isEmpty ? "Problem report" : "Problem: " + stage)
        let head = "**What happened?**\n(Describe what you did and what you saw.)\n\n"
        let tail = "\nThe full report is on your clipboard: paste it below.\n\n"
        let body = head + "**Details**\n" + facts.map { cap($0) }.joined(separator: "\n") + "\n" + tail
        let u = issueBase + "?title=" + enc(title) + "&body=" + enc(body)
        if u.count > 1900 { return issueBase + "?title=" + enc(title) + "&body=" + enc(head + String(tail.drop(while: { $0 == "\n" }))) }
        return u
    }

    /// The feedback address (section 6): the first two lines of about.txt.
    static func feedbackURL(_ files: [ReportFile]) -> String {
        let about = aboutLines(files)
        let body = "**Your feedback**\n\n\n**Details**\n" + (about.count > 1 ? about[0] + "\n" + about[1] + "\n" : "")
        return issueBase + "?labels=feedback&title=" + enc("Feedback: ") + "&body=" + enc(body)
    }

    // MARK: the payload

    enum JSON {
        case null, bool(Bool), int(Int), double(Double), string(String), array([JSON]), object([(String, JSON)])
        func render(_ out: inout String) {
            switch self {
            case .null: out += "null"
            case .bool(let b): out += b ? "true" : "false"
            case .int(let n): out += String(n)
            case .double(let d): out += d == d.rounded() ? String(format: "%.1f", d) : "\(d)"
            case .string(let s): JSON.escape(s, &out)
            case .array(let a): out += "["; for (i, v) in a.enumerated() { if i > 0 { out += "," }; v.render(&out) }; out += "]"
            case .object(let o): out += "{"; for (i, kv) in o.enumerated() { if i > 0 { out += "," }; JSON.escape(kv.0, &out); out += ":"; kv.1.render(&out) }; out += "}"
            }
        }
        static func escape(_ s: String, _ out: inout String) {
            out += "\""; escapedBody(s, &out); out += "\""
        }
        static func escapedBody(_ s: String, _ out: inout String) {
            for u in s.unicodeScalars {
                switch u {
                case "\"": out += "\\\""
                case "\\": out += "\\\\"
                case "\n": out += "\\n"
                case "\t": out += "\\t"
                default:
                    if u.value < 0x20 { out += String(format: "\\u%04x", u.value) } else { out.unicodeScalars.append(u) }
                }
            }
        }
        /// Bytes of the string inside a JSON string, without the quotes.
        static func escapedLength(_ s: String) -> Int { var o = ""; escapedBody(s, &o); return o.utf8.count }
        var text: String { var s = ""; render(&s); return s }
    }

    struct Answers {
        var issues: [Bool?] = []         // one per issue, in order
        var note = "", email = ""
        var ticked: [Bool] = []          // one per file
        // the test vector's shape (difficulty 16, a 6-digit nonce): the fit is made with it, as the C# core and the reference do
        var challenge = "v1.16.1764838800000." + String(repeating: "0", count: 32) + "." + String(repeating: "0", count: 64), nonce = "121421"
    }

    static func payloadValue(_ c: ReportContent, _ a: Answers, files: [ReportFile]) -> JSON {
        let f = c.facts
        var top: [(String, JSON)] = [
            ("app", .string("calendar-desk")), ("version", .string(f.version)), ("build", .string(fitBuild(f.build))), ("os", .string(f.os)),
            ("os_version", .string(fitOsVersion(f.osVersion))), ("arch", .string(fitArch(f.arch))),
            ("translated", f.translated.map { .bool($0) } ?? .null),
            ("free_gb", f.freeGB.map { .double($0) } ?? .null),
            ("trigger", .string(c.trigger.rawValue)),
        ]
        if !c.isFeedback { top += [("stage", .string(c.stage)), ("step", .string(c.step))] }
        top.append(("issues", .array(c.issues.enumerated().map { (n, i) in
            var o: [(String, JSON)] = [("code", .string(i.code)), ("title", .string(i.title))]
            if let d = i.detail, !d.isEmpty { o.append(("detail", .string(String(String.UnicodeScalarView(Scrubber.scrub(d, c.literals).text.unicodeScalars.prefix(2000)))))) }
            let ans = n < a.issues.count ? a.issues[n] : i.answer
            o.append(("confirmed", ans.map { .bool($0) } ?? .null))
            return .object(o)
        })))
        var user: [(String, JSON)] = [("message", .string(cleanNote(a.note)))]
        let e = String(a.email.trimmingCharacters(in: spaceTabNewline).prefix(254))
        if !e.isEmpty { user.append(("email", .string(e))) }
        top.append(("user", .object(user)))
        top.append(("files", .array(files.map { f in
            .object([("name", .string(f.name)), ("kind", .string(f.kind)), ("text", .string(f.text)),
                     ("removed", .object(Removed.kinds.map { ($0, .int(f.removed[$0])) }))])
        })))
        top.append(("scrubber_version", .string(Scrubber.version)))
        top.append(("pow", .object([("challenge", .string(a.challenge)), ("nonce", .string(a.nonce))])))
        return .object(top)
    }

    private static func ticked(_ c: ReportContent, _ a: Answers, _ files: [ReportFile]) -> [ReportFile] {
        files.enumerated().filter { $0.offset < a.ticked.count ? a.ticked[$0.offset] : $0.element.ticked }.map { $0.element }
    }
    static func bodyText(_ c: ReportContent, _ a: Answers, _ files: [ReportFile]) -> String {
        payloadValue(c, a, files: ticked(c, a, files)).text
    }

    /// The whole body at most 1 000 000 bytes: while it is too big, the ticked log file (setup or app-log) with the most text
    /// (ties: the earlier) loses its oldest line; a last line is cut. Returns all the files (as the rows show them).
    static func fitBody(_ c: ReportContent, _ a: Answers, reserve: Int = 0) -> [ReportFile] {
        var files = c.files
        for n in files.indices where n < a.ticked.count { files[n].ticked = a.ticked[n] }
        var a = a; a.ticked = files.map { $0.ticked }
        var size = bodyText(c, a, files).utf8.count + reserve
        // per file being trimmed: its lines, the first one still in, and its bytes; the text is joined once at the end
        var work: [Int: (l: [String], from: Int, bytes: Int)] = [:]
        func flush(_ n: Int) { if let e = work[n] { files[n].text = e.l[e.from...].joined() } }
        while size > ReportLimits.bodyBytes {
            let cands = files.indices.filter { files[$0].ticked && (files[$0].kind == "setup" || files[$0].kind == "app-log") && (work[$0]?.bytes ?? files[$0].bytes) > 0 }
            guard let n = cands.max(by: { ((work[$0]?.bytes ?? files[$0].bytes), -$0) < ((work[$1]?.bytes ?? files[$1].bytes), -$1) }) else { break }
            var e = work[n] ?? (splitLines(files[n].text), 0, files[n].bytes)
            if e.l.count - e.from <= 1 {   // one line left: cut it
                flush(n)
                let cut = cutBytes(files[n].text, max(0, e.bytes - (size - ReportLimits.bodyBytes)))
                files[n].text = cut
                work[n] = (cut.isEmpty ? [] : [cut], 0, cut.utf8.count)
                size = bodyText(c, a, files).utf8.count + reserve
                continue
            }
            let gone = e.l[e.from]
            e.from += 1; e.bytes -= gone.utf8.count
            files[n].omittedLines += 1
            work[n] = e
            size -= JSON.escapedLength(gone)
        }
        for n in work.keys { flush(n) }
        for n in files.indices { files[n].removed = placeholderCounts(files[n].text) }   // the counts are those of the final text
        return files
    }

    static func payload(_ c: ReportContent, _ a: Answers) -> (json: String, files: [ReportFile]) {
        let files = fitBody(c, a)
        var b = a; b.ticked = files.map { $0.ticked }
        return (bodyText(c, b, files), files)
    }

    // MARK: proof of work

    /// Leading zero bits of a SHA-256 digest.
    static func leadingZeroBits(_ d: SHA256.Digest) -> Int {
        var n = 0
        for b in d { if b == 0 { n += 8; continue }; n += b.leadingZeroBitCount; break }
        return n
    }
    /// For n = 0, 1, 2, …: SHA-256 of challenge + decimal(n); the first with at least `difficulty` leading zero bits.
    static func solve(challenge: String, difficulty: Int, cancelled: () -> Bool = { false }) -> Int? {
        var n = 0
        let base = Array(challenge.utf8)
        while true {
            if n & 0xFFFF == 0, cancelled() { return nil }
            var h = SHA256(); h.update(data: base); h.update(data: Array(String(n).utf8))
            if leadingZeroBits(h.finalize()) >= difficulty { return n }
            n += 1
        }
    }
    static func powOK(challenge: String, nonce: String, difficulty: Int) -> Bool {
        var h = SHA256(); h.update(data: Array((challenge + nonce).utf8)); return leadingZeroBits(h.finalize()) >= difficulty
    }

    /// `^v1\.\d{1,2}\.\d{13}\.[0-9a-f]{32}\.[0-9a-f]{64}$`; the difficulty is the larger of the answer's and the number after `v1.`, at most 32.
    static func checkChallenge(_ challenge: String, answered: Int) -> Int? {
        guard challenge.range(of: #"^v1\.\d{1,2}\.\d{13}\.[0-9a-f]{32}\.[0-9a-f]{64}$"#, options: .regularExpression) != nil else { return nil }
        let inName = Int(challenge.split(separator: ".")[1]) ?? 0
        let d = max(answered, inName)
        return d > 32 ? nil : d
    }
}
