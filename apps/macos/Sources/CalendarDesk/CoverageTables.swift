import Foundation
import CryptoKit
import SQLite3

// Test modes (--update-settings-table, --session-table): plain text for the golden checks in Tests/checks/updates.sh and session.sh.
// Nothing here touches the real home folder or the network; every scratch folder is removed at the end.

enum CoverageTables {
    static func yn(_ b: Bool) -> String { b ? "yes" : "no" }

    static func updateSettingsTable() -> [String] {
        var out: [String] = ["== can run"]
        let realKey = Data((0..<32).map { UInt8(($0 * 7 + 3) & 0xff) }).base64EncodedString()
        let feed = "https://example.com/appcast.xml"
        let cases: [(String, [String: Any])] = [
            ("no keys at all", [:]),
            ("empty feed, real key", ["SUFeedURL": "", "SUPublicEDKey": realKey]),
            ("feed, key missing", ["SUFeedURL": feed]),
            ("feed, empty key", ["SUFeedURL": feed, "SUPublicEDKey": ""]),
            ("feed, placeholder key", ["SUFeedURL": feed, "SUPublicEDKey": UpdateFeed.placeholderKey]),
            ("feed, placeholder key with newline and spaces", ["SUFeedURL": feed, "SUPublicEDKey": "  " + UpdateFeed.placeholderKey + " \n"]),
            ("feed, real key (\(realKey.count) chars)", ["SUFeedURL": feed, "SUPublicEDKey": realKey]),
            ("feed is not a string, real key", ["SUFeedURL": 42, "SUPublicEDKey": realKey]),
        ]
        for (name, info) in cases { out.append("\(name): \(yn(UpdateSettings(info: info).canRun))") }

        out.append("== user agent")
        out.append(UpdateSettings.userAgent(version: "0.2.1"))

        out.append("== test environment")
        let rel = TestEnvironment.releaseBundleID
        let names = ["NEXTCAL_COVTEST_A", "NEXTCAL_COVTEST_B", "NEXTCAL_COVTEST_C", "NEXTCAL_COVTEST_D", "NEXTCAL_COVTEST_E"]
        func clear() { names.forEach { unsetenv($0) } }
        func show(_ n: String) -> String { getenv(n).map { String(cString: $0) } ?? "(not set)" }
        let realPath = getenv("PATH").map { String(cString: $0) }, realHome = getenv("HOME").map { String(cString: $0) }
        clear()
        TestEnvironment.apply(info: ["CDTestEnvironment": ["NEXTCAL_COVTEST_A": "a"]], bundleID: rel)
        out.append("release bundle id: NEXTCAL_COVTEST_A = \(show("NEXTCAL_COVTEST_A"))")
        clear()
        TestEnvironment.apply(info: ["CDTestEnvironment": ["NEXTCAL_COVTEST_B": "b", "COVTEST_OTHER": "x", "PATH": "/nonexistent-cov", "HOME": "/nonexistent-cov"]], bundleID: "com.example.test")
        out.append("other bundle id: NEXTCAL_COVTEST_B = \(show("NEXTCAL_COVTEST_B"))")
        out.append("other bundle id: COVTEST_OTHER = \(show("COVTEST_OTHER"))")
        out.append("other bundle id: PATH unchanged = \(yn(getenv("PATH").map { String(cString: $0) } == realPath))")
        out.append("other bundle id: HOME unchanged = \(yn(getenv("HOME").map { String(cString: $0) } == realHome))")
        clear()
        setenv("NEXTCAL_COVTEST_C", "from the caller", 1)
        TestEnvironment.apply(info: ["CDTestEnvironment": ["NEXTCAL_COVTEST_C": "from the plist"]], bundleID: "com.example.test")
        out.append("value set by the caller: NEXTCAL_COVTEST_C = \(show("NEXTCAL_COVTEST_C"))")
        clear()
        TestEnvironment.apply(info: ["CDTestEnvironment": ["NEXTCAL_COVTEST_D": "d"]], bundleID: nil)
        out.append("no bundle id: NEXTCAL_COVTEST_D = \(show("NEXTCAL_COVTEST_D"))")
        clear()
        TestEnvironment.apply(info: nil, bundleID: "com.example.test")
        out.append("no CDTestEnvironment: NEXTCAL_COVTEST_E = \(show("NEXTCAL_COVTEST_E"))")
        clear()
        return out
    }

    // MARK: session

    static func sha256(_ url: URL) -> String {
        guard let d = try? Data(contentsOf: url) else { return "(missing)" }
        return SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined()
    }

    static func makeCookies(at dir: URL, rows: [(String, String, String, Int64)]) {
        var db: OpaquePointer?
        sqlite3_open(dir.appendingPathComponent("cookies.sqlite").path, &db)
        sqlite3_exec(db, "PRAGMA journal_mode=DELETE; CREATE TABLE moz_cookies(name TEXT, value TEXT, host TEXT, expiry INTEGER);", nil, nil, nil)
        for r in rows {
            let esc = { (s: String) in s.replacingOccurrences(of: "'", with: "''") }
            sqlite3_exec(db, "INSERT INTO moz_cookies VALUES ('\(esc(r.0))','\(esc(r.1))','\(esc(r.2))',\(r.3));", nil, nil, nil)
        }
        sqlite3_close(db)
    }

    static func kind(_ e: Error) -> String {
        guard let l = e as? LiveError else { return "other error" }
        return "\(l.kind)"
    }

    static func tempCount() -> Int {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: FileManager.default.temporaryDirectory.path)) ?? []
        return names.filter { $0.hasPrefix("manly-calendar-") }.count
    }

    static func sessionTable() -> [String] {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("covtest-session-\(UUID().uuidString)")
        try? fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        var out: [String] = ["== session cookies"]
        let future = Int64(Date().timeIntervalSince1970) + 86400 * 30
        let past = Int64(Date().timeIntervalSince1970) - 86400
        let p1 = root.appendingPathComponent("profile1"); try? fm.createDirectory(at: p1, withIntermediateDirectories: true)
        makeCookies(at: p1, rows: [
            ("SAPISID", "sapisid-secret-value", ".google.com", future), ("SID", "sid-secret", ".google.com", 0),
            ("HSID", "hsid-secret", "calendar.google.com", future), ("OLD", "old", ".google.com", past),
            ("YT", "yt", ".youtube.com", future), ("ACC", "acc", "accounts.google.com", future)])
        let before = sha256(p1.appendingPathComponent("cookies.sqlite")), tmpBefore = tempCount()
        do {
            let ck = try readSessionCookies(profile: p1)
            let names = ck.header.split(separator: ";").map { $0.split(separator: "=").first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? "" }.sorted()
            out.append("cookie names read: \(names.joined(separator: ", "))")
            out.append("sapisid equals the SAPISID value: \(yn(ck.sapisid == "sapisid-secret-value"))")
        } catch { out.append("unexpected error: \(kind(error))") }
        out.append("live database unchanged: \(yn(sha256(p1.appendingPathComponent("cookies.sqlite")) == before))")
        out.append("temporary copy removed: \(yn(tempCount() == tmpBefore))")

        let p2 = root.appendingPathComponent("profile2"); try? fm.createDirectory(at: p2, withIntermediateDirectories: true)
        makeCookies(at: p2, rows: [("SID", "sid", ".google.com", 0), ("SAPISID", "x", ".youtube.com", future), ("SAPISID", "old", ".google.com", past)])
        do { _ = try readSessionCookies(profile: p2); out.append("no SAPISID: no error (WRONG)") } catch { out.append("no SAPISID: \(kind(error))") }
        let p3 = root.appendingPathComponent("profile3"); try? fm.createDirectory(at: p3, withIntermediateDirectories: true)
        do { _ = try readSessionCookies(profile: p3); out.append("no cookies.sqlite: no error (WRONG)") } catch { out.append("no cookies.sqlite: \(kind(error))") }
        out.append("temporary copy removed after errors: \(yn(tempCount() == tmpBefore))")

        out.append("== sapisid hash")
        let origin = "https://calendar.google.com"
        let h = sapisidHash("abc", origin: origin)
        let parts = h.split(separator: " ", maxSplits: 1).map(String.init)
        if parts.count == 2, parts[0] == "SAPISIDHASH", let us = parts[1].firstIndex(of: "_") {
            let ts = String(parts[1][..<us]), hex = String(parts[1][parts[1].index(after: us)...])
            let isHex = hex.count == 40 && hex.allSatisfy { "0123456789abcdef".contains($0) }
            out.append("SAPISIDHASH <ts>_<\(hex.count) hex>: ts is a number \(yn(Int(ts) != nil)), hex is lowercase hex \(yn(isHex))")
            let again = Insecure.SHA1.hash(data: Data("\(ts) abc \(origin)".utf8)).map { String(format: "%02x", $0) }.joined()
            out.append("hex equals SHA-1 of \"<ts> abc \(origin)\": \(yn(again == hex))")
            out.append("timestamp is within 5 seconds of now: \(yn(abs((Int(ts) ?? 0) - Int(Date().timeIntervalSince1970)) <= 5))")
        } else { out.append("unexpected shape") }

        out.append("== calendar site")
        let old = getenv("NEXTCAL_PWA_DIR").map { String(cString: $0) }
        defer { if let old { setenv("NEXTCAL_PWA_DIR", old, 1) } else { unsetenv("NEXTCAL_PWA_DIR") } }
        func site(_ label: String, _ json: String?) {
            let d = root.appendingPathComponent("pwa-\(label.hashValue & 0xffff)-\(UUID().uuidString.prefix(6))")
            try? fm.createDirectory(at: d, withIntermediateDirectories: true)
            if let json { try? json.write(to: d.appendingPathComponent("config.json"), atomically: true, encoding: .utf8) }
            setenv("NEXTCAL_PWA_DIR", d.path, 1)
            if let s = calendarSite() {
                out.append("\(label): site \(s.id), profile folder \(s.profile.lastPathComponent), name \(s.name), under the pwa folder \(yn(s.profile.deletingLastPathComponent().lastPathComponent == "profiles"))")
            } else { out.append("\(label): none") }
        }
        let other = "\"SITE_OTHER\": {\"profile\": \"PROFILE_OTHER\", \"config\": {\"document_url\": \"https://mail.example.org/\", \"name\": \"Mail\"}, \"manifest\": {\"start_url\": \"https://mail.example.org/\"}}"
        let cal = "\"SITE_CAL\": {\"profile\": \"PROFILE_CAL\", \"config\": {\"document_url\": \"https://example.org/x\", \"name\": \"Google Calendar\"}, \"manifest\": {\"start_url\": \"https://calendar.google.com/\"}}"
        site("two sites", "{\"sites\": {\(other), \(cal)}}")
        site("no calendar site", "{\"sites\": {\(other)}}")
        site("broken config.json", "{\"sites\": {")
        site("no config.json", nil)
        return out
    }
}
