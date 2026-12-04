import Foundation
import CryptoKit

// MARK: - The report form's content: facts, issues, files, the report text, the payload and the limits (docs/spec-report-form.md)
// All pure (the facts come in as values), so the test modes and the window use the same code.
// shared/tests/report_reference.py is the contract: the output must be the same.

enum ReportTrigger: String { case error, menu, afterCrash = "after-crash", feedback }

/// What the report says about this Mac and the app (section 2, "Facts").
struct ReportFacts {
    var version = "0.0.0", build = "unknown", osVersion = "unknown", chip = "unknown chip", arch = "arm64"
    var translated: Bool? = nil
    var freeGB: Double? = nil
    var stage = "running", step = "none"
    var setupLine = "finished"      // about.txt: "Setup stage:"
    var webAppTool: String? = nil   // firefoxpwa --version, nil: not installed
    var engineVersion: String? = nil   // the Firefox runtime's version, nil: not installed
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
    var removedLine: String { removed.line + (omittedLines > 0 ? "; \(omittedLines) oldest line\(omittedLines == 1 ? "" : "s") left out to fit" : "") }
}

/// What the form opens with.
struct ReportContent {
    var trigger: ReportTrigger
    var facts: ReportFacts
    var issues: [ReportIssue]
    var files: [ReportFile]
    var isFeedback: Bool { trigger == .feedback }
}

enum ReportLimits {
    static let maxFiles = 12, fileBytes = 262_144, bodyBytes = 1_000_000
}

enum ReportBuilder {
    // MARK: plain words and fitting to the schema

    /// Characters outside the allowed set become a space, runs of spaces one, trimmed, cut to the limit; empty becomes `unknown`.
    static func fit(_ s: String, allowed: (Unicode.Scalar) -> Bool, limit: Int) -> String {
        var out = "", lastSpace = false
        for u in s.unicodeScalars {
            if allowed(u) && u != " " { out.unicodeScalars.append(u); lastSpace = false }
            else if !lastSpace { out += " "; lastSpace = true }
        }
        var t = out.trimmingCharacters(in: .whitespaces)
        if t.unicodeScalars.count > limit { t = String(String.UnicodeScalarView(t.unicodeScalars.prefix(limit))).trimmingCharacters(in: .whitespaces) }
        return t.isEmpty ? "unknown" : t
    }
    static func isBuildChar(_ u: Unicode.Scalar) -> Bool { (u.isASCII && (CharacterSet.alphanumerics.contains(u) || " ._+-".unicodeScalars.contains(u))) }
    static func isArchChar(_ u: Unicode.Scalar) -> Bool { (u.isASCII && (CharacterSet.alphanumerics.contains(u) || "_.-".unicodeScalars.contains(u))) }
    static func isOsVersionChar(_ u: Unicode.Scalar) -> Bool { u.value >= 0x20 && u.value != 0x7F }
    static func isPlainWord(_ u: Unicode.Scalar) -> Bool { (u.isASCII && (CharacterSet.alphanumerics.contains(u) || " _.,'()/-".unicodeScalars.contains(u))) }
    static func fitBuild(_ s: String) -> String { fit(s, allowed: isBuildChar, limit: 40) }
    static func fitArch(_ s: String) -> String { fit(s, allowed: isArchChar, limit: 16) }
    static func fitOsVersion(_ s: String) -> String { fit(s, allowed: isOsVersionChar, limit: 80) }
    static func plainWords(_ s: String) -> String { fit(s, allowed: isPlainWord, limit: 80) }

    // MARK: about.txt

    static func aboutText(_ f: ReportFacts, system: String = "macOS") -> String {
        let translated = f.translated == nil ? "unknown" : (f.translated! ? "yes (Rosetta)" : "no")
        let free = f.freeGB.map { String(format: "%.1f GB", $0) } ?? "unknown"
        return ["App: Calendar Desk \(f.version) (build \(f.build))", "System: \(system) \(f.osVersion)", "Chip: \(f.chip) (\(f.arch))",
                "Runs translated: \(translated)", "Free disk space: \(free)", "Setup stage: \(f.setupLine)",
                "Web app tool: \(f.webAppTool ?? "not installed")", "Browser engine: \(f.engineVersion ?? "not installed")"].joined(separator: "\n") + "\n"
    }

    // MARK: lines and limits

    /// The text as lines (a final line break is not a line of its own).
    static func lines(_ text: String) -> [Substring] {
        var l = text.split(separator: "\n", omittingEmptySubsequences: false)
        if l.last == "" { l.removeLast() }
        return l
    }
    static func joined(_ lines: [Substring], trailingNewline: Bool) -> String { lines.joined(separator: "\n") + (trailingNewline && !lines.isEmpty ? "\n" : "") }

    /// Cut to at most `limit` bytes of UTF-8 at a character boundary.
    static func cutBytes(_ s: Substring, _ limit: Int) -> String {
        if s.utf8.count <= limit { return String(s) }
        var out = String.UnicodeScalarView(), n = 0
        for u in s.unicodeScalars { let c = String(u).utf8.count; if n + c > limit { break }; out.append(u); n += c }
        return String(out)
    }

    /// A text over `limit` bytes loses its oldest lines first; one line over the limit is cut. Returns the text and the lines left out.
    static func trimOldest(_ text: String, limit: Int) -> (text: String, omitted: Int) {
        if text.utf8.count <= limit { return (text, 0) }
        let trailing = text.hasSuffix("\n")
        var l = lines(text), omitted = 0
        var size = l.reduce(0) { $0 + $1.utf8.count + 1 }
        while l.count > 1, size > limit { size -= l[0].utf8.count + 1; l.removeFirst(); omitted += 1 }
        if size > limit, let only = l.first { return (cutBytes(only, limit - (trailing ? 1 : 0)) + (trailing ? "\n" : ""), omitted) }
        return (joined(l, trailingNewline: trailing), omitted)
    }

    /// Each file within its limit (oldest lines first).
    static func fitFiles(_ files: [ReportFile]) -> [ReportFile] {
        files.map { f in
            var g = f
            let r = trimOldest(f.text, limit: ReportLimits.fileBytes)
            g.text = r.text; g.omittedLines += r.omitted
            return g
        }
    }

    // MARK: building the content

    struct Inputs {
        var trigger: ReportTrigger
        var facts: ReportFacts
        var failure: (step: String, command: String, status: Int?)? = nil   // a setup step failed in this run: its id (profile, site, …)
        var failureLine: String? = nil      // the step's error line (step 1 table)
        var crashFound = false
        var setupLog: String? = nil
        var appLog: String? = nil           // the last 200 lines of the log file
        var literals = ScrubLiterals.none
    }

    static let stepNames = ["profile": "create profile", "site": "install web app", "settings": "save settings", "first-start": "first start", "engine": "download engine"]

    static func build(_ i: Inputs) -> ReportContent {
        var f = i.facts
        let feedback = i.trigger == .feedback
        let failedStepID = i.failure?.step ?? (i.trigger == .error ? "unknown" : nil)
        // stage and step: plain words
        if feedback { f.stage = ""; f.step = "" }
        else {
            f.stage = i.trigger == .error ? "setup" : f.stage
            f.step = failedStepID.map { stepNames[$0] ?? "unknown step" } ?? "none"
        }
        f.setupLine = i.failureLine ?? f.setupLine
        f.build = fitBuild(f.build); f.osVersion = fitOsVersion(f.osVersion); f.arch = fitArch(f.arch)
        var issues: [ReportIssue] = []
        if !feedback {
            if let id = failedStepID {
                var detail: String? = nil
                if let c = i.failure {
                    let d = "command: \(c.command), exit status \(c.status.map(String.init) ?? "none")"
                    detail = Scrubber.scrub(d, i.literals).text
                }
                issues.append(ReportIssue(code: "setup.\(id.replacingOccurrences(of: "-", with: "-"))_failed", title: i.failureLine ?? Strings.errorOpen, detail: detail))
            }
            if i.crashFound { issues.append(ReportIssue(code: "app.quit_unexpectedly", title: "Calendar Desk quit unexpectedly last time.")) }
            if f.translated == true { issues.append(ReportIssue(code: "system.translated", title: "Calendar Desk runs translated (Rosetta).")) }
            if let g = f.freeGB, g < 5 { issues.append(ReportIssue(code: "disk.low", title: String(format: "Only %.1f GB of disk space is free.", g))) }
            if f.webAppTool == nil || f.engineVersion == nil { issues.append(ReportIssue(code: "engine.missing", title: "The browser engine is not installed.")) }
        }
        var files: [ReportFile] = []
        func add(_ name: String, _ kind: String, _ raw: String?, tick: Bool) {
            guard let raw else { return }
            let s = Scrubber.scrub(raw, i.literals)
            files.append(ReportFile(name: name, kind: kind, text: s.text, removed: s.removed, ticked: tick))
        }
        add("about.txt", "diagnostic", aboutText(f), tick: true)
        add("setup.log", "setup", i.setupLog, tick: !feedback)
        add("app.log", "app-log", i.appLog, tick: !feedback)
        return ReportContent(trigger: i.trigger, facts: f, issues: issues, files: fitFiles(files))
    }

    // MARK: sizes

    /// `812 bytes`, `12 KB`, `1.2 MB`: KB = 1024 bytes, whole KB under 100 KB (then also whole KB below 1 MB), one decimal for MB.
    static func sizeText(_ n: Int) -> String {
        if n < 1024 { return "\(n) byte" + (n == 1 ? "" : "s") }
        if n < 1024 * 1024 { return "\(Int((Double(n) / 1024).rounded())) KB" }
        return String(format: "%.1f MB", Double(n) / 1_048_576)
    }

    // MARK: the report text (Copy, Open GitHub Issue…)

    static func reportText(_ c: ReportContent, note: String) -> String {
        var out = [c.isFeedback ? "Calendar Desk feedback" : "Calendar Desk problem report"]
        let about = c.files.first { $0.name == "about.txt" }?.text ?? aboutText(c.facts)
        out += lines(about).map(String.init)
        out.append("")
        if !c.isFeedback {
            out.append("What we noticed:")
            if c.issues.isEmpty { out.append("- Nothing unusual found.") }
            for i in c.issues { out.append("- \(i.title) — \(i.answer == nil ? "Not sure" : (i.answer! ? "Yes" : "No"))") }
            out.append("")
        }
        let n = note.trimmingCharacters(in: .whitespacesAndNewlines)
        out.append(c.isFeedback ? "Your message:" : "What happened:")
        out.append(n.isEmpty ? "(no note)" : Scrubber.clean(n))
        for f in c.files where f.ticked {
            out.append(""); out.append("=== \(f.name) (\(f.removedLine)) ===")
            out.append(f.text.hasSuffix("\n") ? String(f.text.dropLast()) : f.text)
        }
        return out.joined(separator: "\n") + "\n"
    }

    // MARK: GitHub addresses

    private static let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
    static func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: unreserved) ?? "" }
    static let issueBase = "https://github.com/manlybeachlabs/calendar-desk/issues/new"
    private static func cap(_ s: String, _ n: Int = 120) -> String {
        let u = Array(s.unicodeScalars); return u.count <= n ? s : String(String.UnicodeScalarView(u[0..<(n - 1)])) + "…"
    }

    /// The problem issue address: title and the short facts, never the log lines; over 1900 characters it drops the facts.
    static func issueURL(_ c: ReportContent) -> String {
        let f = c.facts
        let title = cap(f.setupLine.isEmpty ? "Problem report" : "Problem: " + f.setupLine)
        let head = "**What happened?**\n(Describe what you did and what you saw.)\n\n"
        let tail = "\nThe full report is on your clipboard: paste it below.\n\n"
        let facts = ["App: Calendar Desk \(f.version) (build \(f.build))", "System: macOS \(f.osVersion)", "Chip: \(f.chip) (\(f.arch))",
                     "Runs translated: " + (f.translated == nil ? "unknown" : (f.translated! ? "yes (Rosetta)" : "no")),
                     "Free disk space: " + (f.freeGB.map { String(format: "%.1f GB", $0) } ?? "unknown"), "Setup stage: " + f.setupLine].map { cap($0) }
        let body = head + "**Details**\n" + facts.joined(separator: "\n") + "\n" + tail
        let u = issueBase + "?title=" + enc(title) + "&body=" + enc(body)
        if u.count > 1900 { return issueBase + "?title=" + enc(title) + "&body=" + enc(head + String(tail.drop(while: { $0 == "\n" }))) }
        return u
    }

    /// The feedback address (section 6).
    static func feedbackURL(version: String, build: String, osVersion: String) -> String {
        let body = "**Your feedback**\n\n\n**Details**\nApp: Calendar Desk \(version) (build \(build))\nSystem: macOS \(osVersion)\n"
        return issueBase + "?labels=feedback&title=Feedback%3A%20&body=" + enc(body)
    }

    // MARK: the payload

    enum JSON {
        case null, bool(Bool), int(Int), double(Double, digits: Int), string(String), array([JSON]), object([(String, JSON)])
        func render(_ out: inout String) {
            switch self {
            case .null: out += "null"
            case .bool(let b): out += b ? "true" : "false"
            case .int(let n): out += String(n)
            case .double(let d, let digits): out += String(format: "%.\(digits)f", d)
            case .string(let s): JSON.escape(s, &out)
            case .array(let a): out += "["; for (i, v) in a.enumerated() { if i > 0 { out += "," }; v.render(&out) }; out += "]"
            case .object(let o): out += "{"; for (i, kv) in o.enumerated() { if i > 0 { out += "," }; JSON.escape(kv.0, &out); out += ":"; kv.1.render(&out) }; out += "}"
            }
        }
        static func escape(_ s: String, _ out: inout String) {
            out += "\""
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
            out += "\""
        }
        var text: String { var s = ""; render(&s); return s }
    }

    struct Answers {
        var issues: [Bool?]              // one per issue, in order
        var note = "", email = ""
        var ticked: [Bool]               // one per file
        var challenge = "", nonce = ""
    }

    static func payloadValue(_ c: ReportContent, _ a: Answers, files: [ReportFile]) -> JSON {
        let f = c.facts
        var top: [(String, JSON)] = [
            ("app", .string("calendar-desk")), ("version", .string(f.version)), ("build", .string(f.build)), ("os", .string("macos")),
            ("os_version", .string(f.osVersion)), ("arch", .string(f.arch)),
            ("translated", f.translated.map { .bool($0) } ?? .null),
            ("free_gb", f.freeGB.map { .double($0, digits: 1) } ?? .null),
            ("trigger", .string(c.trigger.rawValue)),
        ]
        if !c.isFeedback { top += [("stage", .string(plainWords(f.stage))), ("step", .string(plainWords(f.step)))] }
        top.append(("issues", .array(c.issues.enumerated().map { (n, i) in
            var o: [(String, JSON)] = [("code", .string(i.code)), ("title", .string(i.title))]
            if let d = i.detail { o.append(("detail", .string(d))) }
            let ans = n < a.issues.count ? a.issues[n] : i.answer
            o.append(("confirmed", ans.map { .bool($0) } ?? .null))
            return .object(o)
        })))
        var user: [(String, JSON)] = [("message", .string(cleanNote(a.note)))]
        let e = a.email.trimmingCharacters(in: .whitespacesAndNewlines)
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

    /// The note trimmed of spaces at both ends, cleaned as in section 1.0 (not scrubbed).
    static func cleanNote(_ note: String) -> String { Scrubber.clean(note).trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The ticked files, within the body limit: when the body is still too big, the largest log file loses more of its oldest lines.
    static func payload(_ c: ReportContent, _ a: Answers) -> (json: String, files: [ReportFile]) {
        var files = zip(c.files, a.ticked).filter { $0.1 }.map { $0.0 }
        files = Array(files.prefix(ReportLimits.maxFiles))
        var json = payloadValue(c, a, files: files).text
        var guardCount = 0
        while json.utf8.count > ReportLimits.bodyBytes, guardCount < 200 {
            guardCount += 1
            let logs = files.indices.filter { files[$0].kind != "diagnostic" }
            guard let big = logs.max(by: { files[$0].bytes < files[$1].bytes }) else { break }
            let excess = json.utf8.count - ReportLimits.bodyBytes
            let r = trimOldest(files[big].text, limit: max(0, files[big].bytes - excess - 1024))
            if r.omitted == 0 && r.text == files[big].text { break }
            files[big].text = r.text; files[big].omittedLines += r.omitted
            json = payloadValue(c, a, files: files).text
        }
        return (json, files)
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
