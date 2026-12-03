import Foundation

// MARK: - Providers (merged by priority; earlier provider wins on duplicates)

protocol EventProvider {
    var name: String { get }
    func fetch(from: Date, to: Date) throws -> [Event]   // blocking; called off the main thread
}

/// Where Calendar Desk keeps its files. Tests and scratch copies set NEXTCAL_HOME (settings folder), NEXTCAL_PWA_DIR (the folder
/// of the Calendar app's engine, default ~/Library/Application Support/firefoxpwa) and NEXTCAL_APPS_DIR (where the Calendar
/// app bundle lives, default ~/Applications) and NEXTCAL_ENGINE_DIR (the Firefox engine copy, see engineDir), so they never touch the real ones.
enum Config {
    static func envPath(_ key: String) -> URL? {
        guard let p = ProcessInfo.processInfo.environment[key], !p.isEmpty else { return nil }
        return URL(fileURLWithPath: (p as NSString).expandingTildeInPath)
    }
    /// The user's home folder ($HOME when set, so tests can use a scratch home).
    static var homeDir: URL {
        if let h = ProcessInfo.processInfo.environment["HOME"], !h.isEmpty { return URL(fileURLWithPath: h) }
        return FileManager.default.homeDirectoryForCurrentUser
    }
    static let dir: URL = {
        if let custom = envPath("NEXTCAL_HOME") { return custom }
        return homeDir.appendingPathComponent(".config/manly-calendar")   // no side effects here: every command-line mode reads this
    }()
    /// Only the app's real launch (and `--config-dir --launch` in the tests) calls this: the one-time copy from the early build.
    static func prepareForLaunch() { gateCleanup(); LegacyMigration.runIfReal(home: homeDir, newDir: dir) }
    /// Early versions kept a copy of the calendar feed here. Nothing reads it, so it is deleted (it holds every event).
    static func removeLegacyCache() { try? FileManager.default.removeItem(at: dir.appendingPathComponent("cache.ics")) }
    static var keyFile: URL { dir.appendingPathComponent("web-api-key.txt") }
    static var firstRunFlag: URL { dir.appendingPathComponent("first-run-done") }
    static var icsURLFile: URL { dir.appendingPathComponent("ics-url.txt") }
    static var pwaBase: URL {
        envPath("NEXTCAL_PWA_DIR") ?? homeDir.appendingPathComponent("Library/Application Support/firefoxpwa")
    }
    static var appsDir: URL {
        envPath("NEXTCAL_APPS_DIR") ?? homeDir.appendingPathComponent("Applications")
    }
    /// The folder of Calendar Desk's own Firefox engine: NEXTCAL_ENGINE_DIR, else `engine` in NEXTCAL_HOME, else Application Support.
    static var engineDir: URL {
        envPath("NEXTCAL_ENGINE_DIR") ?? envPath("NEXTCAL_HOME")?.appendingPathComponent("engine")
            ?? homeDir.appendingPathComponent("Library/Application Support/Calendar Desk/Engine")
    }
    static var engineApp: URL { engineDir.appendingPathComponent("Firefox.app") }
    /// Written when the engine started and ended before a window showed; holds the engine version and the time.
    static var engineFailedMarker: URL { engineDir.appendingPathComponent("engine-failed") }
    static func ensureDir() {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }
    static func icsSource() -> String? {
        if let p = ProcessInfo.processInfo.environment["NEXTCAL_ICS_FILE"], !p.isEmpty { return p }
        guard let s = try? String(contentsOf: icsURLFile, encoding: .utf8) else { return nil }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}

struct ICSProvider: EventProvider {
    let name = "ics"
    let source: String

    func fetch(from: Date, to: Date) throws -> [Event] {
        var text: String
        if source.lowercased().hasPrefix("http") || source.lowercased().hasPrefix("webcal") {   // file:// and plain paths are read below
            let urlStr = source.replacingOccurrences(of: "webcal://", with: "https://")
            guard let url = URL(string: urlStr) else { throw NSError(domain: "ics", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid ICS URL"]) }
            var req = URLRequest(url: url); req.timeoutInterval = 20; req.cachePolicy = .reloadIgnoringLocalCacheData
            let sem = DispatchSemaphore(value: 0)
            var data: Data?; var err: Error?; var status = 0
            plainSession.dataTask(with: req) { d, resp, e in
                data = d; err = e; status = (resp as? HTTPURLResponse)?.statusCode ?? 0; sem.signal()
            }.resume()
            sem.wait()
            if let e = err { throw e }
            guard let d = data, status == 200, let t = String(data: d, encoding: .utf8) else {
                throw NSError(domain: "ics", code: status, userInfo: [NSLocalizedDescriptionKey: "ICS download failed (HTTP \(status))"])
            }
            text = t
        } else {
            let path = source.hasPrefix("file://") ? (URL(string: source)?.path ?? source) : source
            text = try String(contentsOfFile: (path as NSString).expandingTildeInPath, encoding: .utf8)
        }
        guard text.contains("BEGIN:VCALENDAR") else { throw NSError(domain: "ics", code: 2, userInfo: [NSLocalizedDescriptionKey: "not a calendar file"]) }
        return buildEvents(parseCalendar(text), from: from, to: to, source: name)
    }
}

func mergeEvents(_ lists: [[Event]]) -> [Event] {
    var seen = Set<String>()
    var out: [Event] = []
    for list in lists {
        for e in list {
            let key = "\(e.uid)|\(Int(e.start.timeIntervalSince1970))"
            if seen.insert(key).inserted { out.append(e) }
        }
    }
    return out.sorted { $0.start < $1.start }
}

