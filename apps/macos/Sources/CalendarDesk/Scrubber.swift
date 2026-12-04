import Foundation
import SystemConfiguration

// MARK: - The scrubber (docs/spec-report-form.md, section 1)
// One pure function, `Scrubber.scrub(text, literals)`, for every log line written to disk and for every file of a report.
// The rules are the table below; a test (`--report-rules`) checks it against shared/tests/report-contract/rules.json.
// shared/tests/report_reference.py is the contract for everything else.

/// What a scrub removed, by kind (the report's `removed`).
struct Removed: Equatable {
    var emails = 0, names = 0, paths = 0, links = 0, tokens = 0, titles = 0
    static let kinds = ["emails", "names", "paths", "links", "tokens", "titles"]
    subscript(_ kind: String) -> Int {
        get { switch kind { case "emails": return emails; case "names": return names; case "paths": return paths; case "links": return links; case "tokens": return tokens; default: return titles } }
        set { switch kind { case "emails": emails = newValue; case "names": names = newValue; case "paths": paths = newValue; case "links": links = newValue; case "tokens": tokens = newValue; default: titles = newValue } }
    }
    var total: Int { emails + names + paths + links + tokens + titles }
    /// `{"emails":0,"names":0,...}` in the contract's order.
    var json: String { "{" + Removed.kinds.map { "\"\($0)\":\(self[$0])" }.joined(separator: ",") + "}" }
    var dictionary: [String: Int] { Dictionary(uniqueKeysWithValues: Removed.kinds.map { ($0, self[$0]) }) }
    mutating func add(_ o: Removed) { for k in Removed.kinds { self[k] += o[k] } }
    /// `removed: 2 emails, 1 name, 3 paths` (singular for 1, zero kinds left out); `nothing to remove` when all are zero.
    var line: String {
        let parts = Removed.kinds.compactMap { k -> String? in
            let n = self[k]; if n == 0 { return nil }
            let word = n == 1 ? String(k.dropLast()) : k
            return "\(n) \(word)"
        }
        return parts.isEmpty ? "nothing to remove" : "removed: " + parts.joined(separator: ", ")
    }
}

/// The things that cannot be found by pattern: meeting titles the app holds, the person's full name, the computer's name, the account name.
struct ScrubLiterals {
    var titles: [String] = [], fullName = "", computerName = "", account = ""
    static let none = ScrubLiterals()
    /// This Mac's own: full name, computer name, account name, and the meeting titles the app holds now.
    /// The titles are read on the main thread (they belong to the menu's data); other threads use the last list read there.
    static func current() -> ScrubLiterals {
        titleLock.lock(); defer { titleLock.unlock() }
        if Thread.isMainThread { titleCache = ProblemReport.knownTitles() }
        return ScrubLiterals(titles: titleCache, fullName: NSFullUserName(), computerName: ScrubLiterals.macComputerName, account: NSUserName())
    }
    private static let titleLock = NSRecursiveLock()
    private static var titleCache: [String] = []
    /// The name shown in System Settings > General > About (cached: it does not change while the app runs).
    static let macComputerName: String = {
        if let n = SCDynamicStoreCopyComputerName(nil, nil) as String?, !n.isEmpty { return n }
        return Host.current().localizedName ?? ""
    }()
}

enum Scrubber {
    enum Category: String { case titles, tokens, links, emails, names, paths }
    struct Rule { let id: String; let category: Category; let pattern: String; let flags: String; let replacement: String }

    /// The rules of shared/tests/report-contract/rules.json (version "2"), in order.
    static let version = "2"
    static let rules: [Rule] = [
        Rule(id: "marked-title", category: .titles, pattern: #"\[\[title:[^\]\n]*\]\]"#, flags: "", replacement: #"[title]"#),
        Rule(id: "private-key", category: .tokens, pattern: #"-----BEGIN [A-Z ]{0,40}PRIVATE KEY-----[\s\S]{0,16384}?-----END [A-Z ]{0,40}PRIVATE KEY-----"#, flags: "", replacement: #"[private key]"#),
        Rule(id: "meeting-link", category: .links, pattern: #"\b(?:https?://)?(?:meet\.google\.com|(?:[a-z0-9-]{1,63}\.)?zoom\.us|teams\.microsoft\.com|teams\.live\.com|[a-z0-9-]{1,63}\.webex\.com|whereby\.com|meet\.jit\.si|calendar\.google\.com/calendar/ical)/[^\s\"'<>)\]]{0,2048}"#, flags: "i", replacement: #"[meeting link]"#),
        Rule(id: "url-query", category: .links, pattern: #"\b((?:https?|ftp)://[^\s\"'<>?#)\]]{1,2048})[?#][^\s\"'<>)\]\[][^\s\"'<>)\]]{0,2048}"#, flags: "i", replacement: #"$1?[removed]"#),
        Rule(id: "cookie-header", category: .tokens, pattern: #"^([ \t]*(?:set-)?cookie[ \t]*:)[ \t]*[^\s\[].*$"#, flags: "im", replacement: #"$1 [token]"#),
        Rule(id: "authorization", category: .tokens, pattern: #"\b(bearer|basic)[ \t]+[A-Za-z0-9._~+/=-]{8,4096}"#, flags: "i", replacement: #"$1 [token]"#),
        Rule(id: "jwt", category: .tokens, pattern: #"\beyJ[A-Za-z0-9_-]{5,4096}\.[A-Za-z0-9_-]{5,4096}\.[A-Za-z0-9_-]{5,4096}"#, flags: "", replacement: #"[token]"#),
        Rule(id: "known-key", category: .tokens, pattern: #"\b(?:ghp_[A-Za-z0-9]{20,512}|github_pat_[A-Za-z0-9_]{20,512}|sk-[A-Za-z0-9_-]{20,512}|xox[abprs]-[A-Za-z0-9-]{10,512}|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{35}|ya29\.[0-9A-Za-z_-]{20,512})"#, flags: "", replacement: #"[token]"#),
        Rule(id: "secret-value", category: .tokens, pattern: #"\b((?:access_token|refresh_token|id_token|auth_token|token|api[_-]?key|secret|client_secret|password|passwd|pwd|session|session_?id|sid|ssid|hsid|apisid|sapisid|__Secure-[A-Za-z0-9-]+)"?[ \t]*[:=][ \t]*"?)[^\s"&;,\[][^\s"&;,]{3,4096}"#, flags: "i", replacement: #"$1[token]"#),
        Rule(id: "email", category: .emails, pattern: #"[A-Za-z0-9._%+-]{1,64}@[A-Za-z0-9-]{1,63}(?:\.[A-Za-z0-9-]{1,63}){0,8}\.[A-Za-z]{2,24}"#, flags: "", replacement: #"[email]"#),
        Rule(id: "email-encoded", category: .emails, pattern: #"[A-Za-z0-9._+-]{1,64}%40[A-Za-z0-9-]{1,63}(?:\.[A-Za-z0-9-]{1,63}){0,8}\.[A-Za-z]{2,24}"#, flags: "", replacement: #"[email]"#),
        Rule(id: "windows-home", category: .names, pattern: #"\b[A-Za-z]:[\\/]+Users[\\/]+[^\\/\r\n\t"\':]+"#, flags: "i", replacement: #"~"#),
        Rule(id: "mac-home", category: .names, pattern: #"/Users/[^/\s"':]+"#, flags: "", replacement: #"~"#),
        Rule(id: "linux-home", category: .names, pattern: #"/home/[^/\s"':]+"#, flags: "", replacement: #"~"#),
        Rule(id: "linux-media", category: .names, pattern: #"/(media|run/media)/[^/\s"\':\[][^/\s"\':]*"#, flags: "", replacement: #"/$1/[user]"#),
        Rule(id: "host-name", category: .names, pattern: #"\b[A-Za-z0-9][A-Za-z0-9'’-]{0,62}\.local\b"#, flags: "", replacement: #"[host].local"#),
        Rule(id: "mac-address", category: .names, pattern: #"\b(?:[0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}\b"#, flags: "", replacement: #"[mac]"#),
        Rule(id: "ipv4", category: .names, pattern: #"\b(?:[0-9]{1,3}\.){3}[0-9]{1,3}\b"#, flags: "", replacement: #"[ip]"#),
        Rule(id: "mac-temp", category: .paths, pattern: #"/(?:private/)?var/folders/[A-Za-z0-9_+-]+/[A-Za-z0-9_+-]+"#, flags: "", replacement: #"/var/folders/[temp]"#),
        Rule(id: "volume-name", category: .paths, pattern: #"/Volumes/[^/\r\n\t"\[][^/\r\n\t"]*"#, flags: "", replacement: #"/Volumes/[disk]"#),
    ]

    private static func options(_ flags: String) -> NSRegularExpression.Options {
        // `.useUnixLineSeparators`: only \n ends a line, as in the other systems (^ and $ with m, and the dot)
        var o: NSRegularExpression.Options = [.useUnixLineSeparators]
        if flags.contains("i") { o.insert(.caseInsensitive) }
        if flags.contains("m") { o.insert(.anchorsMatchLines) }
        return o
    }
    private static let compiled: [(Rule, NSRegularExpression)] = rules.map { ($0, try! NSRegularExpression(pattern: $0.pattern, options: options($0.flags))) }

    /// Step 0: `\r\n` and a lone `\r` become `\n`; the characters the service refuses in long text go.
    static func clean(_ text: String) -> String {
        var out = String.UnicodeScalarView()
        var prevCR = false
        for s in text.unicodeScalars {
            let v = s.value
            if v == 0x0D { out.append("\n"); prevCR = true; continue }
            if v == 0x0A, prevCR { prevCR = false; continue }
            prevCR = false
            switch v {
            case 0...8, 0x0B, 0x0C, 0x0E...0x1F, 0x7F, 0xAD, 0x61C, 0x200B...0x200F, 0x2028...0x202E, 0x2060...0x2069, 0xFEFF: continue
            default: out.append(s)
            }
        }
        return String(out)
    }

    private static func replaceAll(_ re: NSRegularExpression, in text: String, template: String) -> (String, Int) {
        let range = NSRange(location: 0, length: (text as NSString).length)
        let n = re.numberOfMatches(in: text, range: range)
        if n == 0 { return (text, 0) }
        return (re.stringByReplacingMatches(in: text, range: range, withTemplate: template), n)
    }
    /// The words inside a replacement: a literal found inside one of them is skipped (it would rewrite the placeholders).
    static let placeholderWords = ["email", "name", "user", "host", "title", "token", "ip", "mac", "removed", "temp", "disk", "meeting link", "private key", "local"]
    private static func literal(_ text: String, _ value: String, _ replacement: String, wholeWord: Bool = false) -> (String, Int) {
        guard value.unicodeScalars.count >= 3, !placeholderWords.contains(where: { $0.contains(value.lowercased()) }) else { return (text, 0) }
        let escaped = NSRegularExpression.escapedPattern(for: value)
        let pattern = wholeWord ? "(?<!\\w)" + escaped + "(?!\\w)" : escaped
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return (text, 0) }
        return replaceAll(re, in: text, template: NSRegularExpression.escapedTemplate(for: replacement))
    }

    /// The computer name in each form: as given, spaces as `-`, `'` and `’` removed and spaces as `-`; longest first, duplicates once.
    static func hostForms(_ name: String) -> [String] {
        let forms = [name, name.replacingOccurrences(of: " ", with: "-"),
                     name.replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "\u{2019}", with: "").replacingOccurrences(of: " ", with: "-")]
        var seen = Set<String>(), out: [String] = []
        for f in forms.sorted(by: { $0.count > $1.count }) where !seen.contains(f) { seen.insert(f); out.append(f) }
        return out
    }

    /// `scrub(text, literals) -> (text, removed)`.
    static func scrub(_ input: String, _ lit: ScrubLiterals = .none) -> (text: String, removed: Removed) {
        var text = clean(input)
        var removed = Removed()
        for (rule, re) in compiled {
            let r = replaceAll(re, in: text, template: rule.replacement)
            text = r.0; removed[rule.category.rawValue] += r.1
        }
        for t in lit.titles { let r = literal(text, t, "[title]"); text = r.0; removed.titles += r.1 }
        let n = literal(text, lit.fullName, "[name]"); text = n.0; removed.names += n.1
        for h in hostForms(lit.computerName) { let r = literal(text, h, "[host]"); text = r.0; removed.names += r.1 }
        let u = literal(text, lit.account, "[user]", wholeWord: true); text = u.0; removed.names += u.1
        return (text, removed)
    }

    /// For every log line written to disk: this Mac's literals and the rules.
    static func line(_ raw: String) -> String { scrub(raw, .current()).text }

    /// `--report-rules`: the table as JSON, to compare with rules.json.
    static func rulesJSON() -> String {
        let list = rules.map { ["id": $0.id, "category": $0.category.rawValue, "pattern": $0.pattern, "flags": $0.flags, "replacement": $0.replacement] }
        let d: [String: Any] = ["version": version, "rules": list]
        return String(decoding: (try? JSONSerialization.data(withJSONObject: d, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data(), as: UTF8.self)
    }
}
