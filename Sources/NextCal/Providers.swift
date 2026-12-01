import Foundation

// MARK: - Providers (merged by priority; earlier provider wins on duplicates)

protocol EventProvider {
    var name: String { get }
    func fetch(from: Date, to: Date) throws -> [Event]   // blocking; called off the main thread
}

enum Config {
    static let dir: URL = {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let dir = home.appendingPathComponent(".config/nextcal")
        let legacy = home.appendingPathComponent(".config/gcal-menubar")      // early name of this project
        if !FileManager.default.fileExists(atPath: dir.path), FileManager.default.fileExists(atPath: legacy.path) {
            try? FileManager.default.moveItem(at: legacy, to: dir)
        }
        return dir
    }()
    static var cacheFile: URL { dir.appendingPathComponent("cache.ics") }
    static var keyFile: URL { dir.appendingPathComponent("web-api-key.txt") }
    static func ensureDir() {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }
    static func icsSource() -> String? {
        if let p = ProcessInfo.processInfo.environment["NEXTCAL_ICS_FILE"], !p.isEmpty { return p }
        guard let s = try? String(contentsOf: dir.appendingPathComponent("ics-url.txt"), encoding: .utf8) else { return nil }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}

struct ICSProvider: EventProvider {
    let name = "ics"
    let source: String

    func fetch(from: Date, to: Date) throws -> [Event] {
        var text: String
        if source.lowercased().hasPrefix("http") || source.lowercased().hasPrefix("webcal") {
            let urlStr = source.replacingOccurrences(of: "webcal://", with: "https://")
            guard let url = URL(string: urlStr) else { throw NSError(domain: "ics", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid ICS URL"]) }
            var req = URLRequest(url: url); req.timeoutInterval = 20
            let sem = DispatchSemaphore(value: 0)
            var data: Data?; var err: Error?; var status = 0
            URLSession.shared.dataTask(with: req) { d, resp, e in
                data = d; err = e; status = (resp as? HTTPURLResponse)?.statusCode ?? 0; sem.signal()
            }.resume()
            sem.wait()
            if let e = err { throw e }
            guard let d = data, status == 200, let t = String(data: d, encoding: .utf8) else {
                throw NSError(domain: "ics", code: status, userInfo: [NSLocalizedDescriptionKey: "ICS download failed (HTTP \(status))"])
            }
            text = t
            try? FileManager.default.createDirectory(at: Config.dir, withIntermediateDirectories: true)
            try? t.write(to: Config.cacheFile, atomically: true, encoding: .utf8)
        } else {
            text = try String(contentsOfFile: (source as NSString).expandingTildeInPath, encoding: .utf8)
        }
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

