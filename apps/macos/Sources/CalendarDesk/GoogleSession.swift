import Cocoa
import CryptoKit
import SQLite3

// MARK: - Browser-session provider
// Reuses the Google login that already lives in the Google Calendar app's own Firefox profile and calls the same
// web-client endpoint the calendar page itself uses. No OAuth client and no Google Cloud project involved.
// Cookies and keys are never printed or logged.

/// The sequence of statuses a fake live poll answers with, one per poll (the last one repeats). Tests only.
enum FakeHTTP {
    /// One poll's answer: an HTTP status, or the tokens `offline` (no network) and `signedout` (no sign-in cookie).
    enum Answer { case status(Int), offline, signedOut }
    private static var index = 0
    static var last: Int?   // the last integer status; -1 for `offline`, -2 for `signedout`
    static func nextAnswer() -> Answer? {
        guard let raw = ProcessInfo.processInfo.environment["NEXTCAL_FAKE_HTTP_STATUS"], !raw.isEmpty else { return nil }
        let seq = raw.split(separator: ",").compactMap { tok -> Answer? in
            let t = tok.trimmingCharacters(in: .whitespaces)
            if let n = Int(t) { return .status(n) }
            return t == "offline" ? .offline : (t == "signedout" ? .signedOut : nil)
        }
        guard !seq.isEmpty else { return nil }
        defer { index += 1 }
        let a = seq[min(index, seq.count - 1)]
        switch a { case .status(let n): last = n; case .offline: last = -1; case .signedOut: last = -2 }
        return a
    }
    static func next() -> Int? { if case .status(let n)? = nextAnswer() { return n }; return nil }
}

func fail(_ msg: String) -> NSError { NSError(domain: "manly-calendar", code: 1, userInfo: [NSLocalizedDescriptionKey: msg]) }

func pctEncode(_ s: String) -> String {
    s.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")) ?? s
}

func writePrivate(_ data: Data, to url: URL) {
    Config.ensureDir()
    // a new file in the same folder, mode 600 from its first byte, then renamed into place: never readable by others, never half written
    let tmp = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString).tmp")
    let fd = open(tmp.path, O_WRONLY | O_CREAT | O_EXCL, 0o600)
    guard fd >= 0 else { return }
    let ok = data.withUnsafeBytes { buf -> Bool in
        var off = 0
        while off < buf.count { let n = write(fd, buf.baseAddress! + off, buf.count - off); if n <= 0 { return false }; off += n }
        return true
    }
    close(fd)
    if ok, rename(tmp.path, url.path) == 0 { return }
    try? FileManager.default.removeItem(at: tmp)
}

/// One session for all requests, without a cache: calendar answers are never kept in memory or on disk.
let plainSession: URLSession = {
    let c = URLSessionConfiguration.ephemeral
    c.urlCache = nil
    c.requestCachePolicy = .reloadIgnoringLocalCacheData
    return URLSession(configuration: c)
}()

func httpFull(_ req: URLRequest) throws -> (Data, HTTPURLResponse) {
    let sem = DispatchSemaphore(value: 0)
    var out: (Data, HTTPURLResponse)?; var err: Error?
    plainSession.dataTask(with: req) { d, r, e in
        if let d = d, let r = r as? HTTPURLResponse { out = (d, r) }
        err = e; sem.signal()
    }.resume()
    sem.wait()
    if let o = out { return o }
    throw LiveError(kind: .offline, detail: err?.localizedDescription ?? "no response")
}

struct SessionCookies { var header: String; var sapisid: String }

let webUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10.15; rv:161.0) Gecko/20100101 Firefox/161.0"

/// The "Google Calendar" web app in firefoxpwa's config: its site id and its Firefox profile folder.
func calendarSite() -> (id: String, profile: URL, name: String)? {
    let base = Config.pwaBase
    guard let d = try? Data(contentsOf: base.appendingPathComponent("config.json")),
          let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
          let sites = j["sites"] as? [String: Any] else { return nil }
    for (id, v) in sites {
        guard let s = v as? [String: Any], let cfg = s["config"] as? [String: Any], let prof = s["profile"] as? String else { continue }
        let doc = (cfg["document_url"] as? String) ?? ""
        let start = ((s["manifest"] as? [String: Any])?["start_url"] as? String) ?? ""
        if (doc + " " + start).contains("calendar.google.com") {
            return (id, base.appendingPathComponent("profiles/\(prof)"), (cfg["name"] as? String) ?? "Calendar")
        }
    }
    return nil
}

func calendarProfileDir() -> URL? {
    if let p = ProcessInfo.processInfo.environment["NEXTCAL_PROFILE_DIR"] { return URL(fileURLWithPath: p) }
    guard let dir = calendarSite()?.profile else { return nil }
    return FileManager.default.fileExists(atPath: dir.appendingPathComponent("cookies.sqlite").path) ? dir : nil
}


func readSessionCookies(profile: URL) throws -> SessionCookies {
    let fm = FileManager.default
    let tmp = fm.temporaryDirectory.appendingPathComponent("manly-calendar-\(UUID().uuidString)")
    try fm.createDirectory(at: tmp, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    defer { try? fm.removeItem(at: tmp) }
    for f in ["cookies.sqlite", "cookies.sqlite-wal", "cookies.sqlite-shm"] {      // copy: never touch the live database
        let src = profile.appendingPathComponent(f)
        if fm.fileExists(atPath: src.path) { try fm.copyItem(at: src, to: tmp.appendingPathComponent(f)) }
    }
    var db: OpaquePointer?
    guard sqlite3_open_v2(tmp.appendingPathComponent("cookies.sqlite").path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else {
        throw LiveError(kind: .loginUnreadable, detail: "cannot open the cookie database")
    }
    defer { sqlite3_close(db) }
    var stmt: OpaquePointer?
    let sql = "SELECT name, value FROM moz_cookies WHERE host IN ('.google.com','calendar.google.com','.calendar.google.com') AND (expiry = 0 OR expiry > ?)"
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { throw LiveError(kind: .loginUnreadable, detail: "cannot read the cookie database") }
    defer { sqlite3_finalize(stmt) }
    sqlite3_bind_int64(stmt, 1, Int64(Date().timeIntervalSince1970))
    var pairs: [String] = []
    var sapisid = ""
    while sqlite3_step(stmt) == SQLITE_ROW {
        guard let n = sqlite3_column_text(stmt, 0), let v = sqlite3_column_text(stmt, 1) else { continue }
        let name = String(cString: n), value = String(cString: v)
        pairs.append("\(name)=\(value)")
        if name == "SAPISID" { sapisid = value }
    }
    if sapisid.isEmpty { throw LiveError(kind: .notSignedIn, detail: "no SAPISID cookie") }
    return SessionCookies(header: pairs.joined(separator: "; "), sapisid: sapisid)
}

func sapisidHash(_ sapisid: String, origin: String) -> String {
    let ts = Int(Date().timeIntervalSince1970)
    let digest = Insecure.SHA1.hash(data: Data("\(ts) \(sapisid) \(origin)".utf8))
    return "SAPISIDHASH \(ts)_" + digest.map { String(format: "%02x", $0) }.joined()
}

/// Finds the web client's public API key(s) in the calendar page. Throws if the login session has expired.
func discoverAPIKeys(_ ck: SessionCookies) throws -> [String] {
    var req = URLRequest(url: URL(string: "https://calendar.google.com/calendar/u/0/r")!)
    req.timeoutInterval = 20; req.httpShouldHandleCookies = false
    req.setValue(ck.header, forHTTPHeaderField: "Cookie")
    req.setValue(webUserAgent, forHTTPHeaderField: "User-Agent")
    let (d, r) = try httpFull(req)
    if r.url?.host == "accounts.google.com" { throw LiveError(kind: .http, status: 401, detail: "redirected to the sign-in page") }
    if r.statusCode != 200 { throw LiveError(kind: .http, status: r.statusCode, detail: "calendar page") }
    let html = String(decoding: d, as: UTF8.self)
    let ns = html as NSString
    var seen = Set<String>(); var keys: [String] = []
    if let re = try? NSRegularExpression(pattern: "AIza[0-9A-Za-z_\\-]{35}") {
        for m in re.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let k = ns.substring(with: m.range)
            if seen.insert(k).inserted { keys.append(k) }
        }
    }
    return keys
}

func sessionGET(_ url: String, key: String, _ ck: SessionCookies, authuser: Int = 0) throws -> (Int, [String: Any]) {
    var req = URLRequest(url: URL(string: url + (url.contains("?") ? "&" : "?") + "key=" + key)!)
    req.timeoutInterval = 20; req.httpShouldHandleCookies = false
    req.setValue(ck.header, forHTTPHeaderField: "Cookie")
    req.setValue(sapisidHash(ck.sapisid, origin: "https://calendar.google.com"), forHTTPHeaderField: "Authorization")
    req.setValue(String(authuser), forHTTPHeaderField: "X-Goog-AuthUser")
    req.setValue("https://clients6.google.com", forHTTPHeaderField: "Origin")
    req.setValue("https://calendar.google.com", forHTTPHeaderField: "X-Origin")
    req.setValue("https://calendar.google.com/", forHTTPHeaderField: "Referer")
    req.setValue(webUserAgent, forHTTPHeaderField: "User-Agent")
    req.setValue("application/json", forHTTPHeaderField: "Accept")
    let (d, r) = try httpFull(req)
    return (r.statusCode, (try? JSONSerialization.jsonObject(with: d) as? [String: Any]) ?? [:])
}

struct BrowserSessionProvider: EventProvider {
    let name = "calendar-app"

    func fetch(from: Date, to: Date) throws -> [Event] {
        if let answer = FakeHTTP.nextAnswer() {   // tests: NEXTCAL_FAKE_HTTP_STATUS="401,offline,signedout,200": one answer per poll, no network
            switch answer {
            case .offline: throw LiveError(kind: .offline, detail: "fake offline")
            case .signedOut: throw LiveError(kind: .notSignedIn, detail: "fake signed out")
            case .status(let fake):
                if fake == 200 {   // tests: NEXTCAL_FAKE_HTTP_EVENTS=<calendar file> gives a good poll some meetings (unset: none, as always)
                    guard let f = ProcessInfo.processInfo.environment["NEXTCAL_FAKE_HTTP_EVENTS"], !f.isEmpty,
                          let text = try? String(contentsOfFile: f, encoding: .utf8) else { return [] }
                    return buildEvents(parseCalendar(text), from: from, to: to, source: name)
                }
                throw LiveError(kind: .http, status: fake, detail: "fake status \(fake)")
            }
        }
        guard let profile = calendarProfileDir() else { throw LiveError(kind: .notSignedIn, detail: "no Calendar app profile") }
        let ck = try readSessionCookies(profile: profile)
        let listURL = "https://clients6.google.com/calendar/v3/users/me/calendarList?minAccessRole=reader&maxResults=250"

        var key = (try? String(contentsOf: Config.keyFile, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var list: [String: Any]?
        var lastStatus = 0
        if !key.isEmpty {
            let (s, j) = try sessionGET(listURL, key: key, ck)
            if s == 200 { list = j } else { lastStatus = s }
            if s == 429 { throw LiveError(kind: .http, status: 429, detail: "calendar list") }   // too many requests: stop at once, no second try
        }
        if list == nil {
            for k in try discoverAPIKeys(ck) {
                let (s, j) = try sessionGET(listURL, key: k, ck)
                if s == 200 { key = k; list = j; writePrivate(Data(k.utf8), to: Config.keyFile); break }
                lastStatus = s
                if s == 429 { throw LiveError(kind: .http, status: 429, detail: "calendar list") }
            }
        }
        guard let calendars = list else {
            throw LiveError(kind: lastStatus == 0 ? .changed : .http, status: lastStatus, detail: "could not read the calendar list (Google may have changed its web API)")
        }

        // Several accounts (REQ-ACC-01): index 0 is read as always. The others (1 to 5, X-Goog-AuthUser) are looked for when the lists are
        // read (every 30 minutes, or when Settings asks). Index 1 not answering 200 means one account, exactly as before.
        // NOT TESTED AGAINST GOOGLE (go/no-go REQ-ACC-00 needs a sign-in): see docs/research/feasibility-reminders-accounts.md.
        let reg = CalendarRegistry.shared
        func primaryAddress(_ l: [String: Any]) -> String? {
            (l["items"] as? [[String: Any]])?.first { ($0["primary"] as? Bool) == true }.flatMap { $0["id"] as? String }
        }
        func info(_ address: String, _ l: [String: Any]) -> AccountInfo {
            AccountInfo(address: address, calendars: (l["items"] as? [[String: Any]] ?? []).compactMap { c in
                guard let id = c["id"] as? String else { return nil }
                return CalendarInfo(id: id, name: (c["summaryOverride"] as? String) ?? (c["summary"] as? String) ?? id,
                                    color: c["backgroundColor"] as? String, googleSelected: (c["selected"] as? Bool) == true)
            })
        }
        var accounts: [(info: AccountInfo, index: Int)]
        let zero = info(primaryAddress(calendars) ?? "", calendars)
        if let cached = reg.cachedLive(at: now()), cached[0].info.address == zero.address {
            accounts = cached; accounts[0].info = zero
        } else {
            var lists: [Int: [String: Any]] = [0: calendars]
            let found = try discoverAccounts { i in
                if i == 0 { return AccountAnswer(status: 200, address: primaryAddress(calendars)) }
                do {
                    let (s, j) = try sessionGET(listURL, key: key, ck, authuser: i)
                    if s == 429 { throw LiveError(kind: .http, status: 429, detail: "calendar list") }
                    if s == 200 { lists[i] = j }
                    return AccountAnswer(status: s, address: s == 200 ? primaryAddress(j) : nil)
                } catch let e as LiveError where e.status == 429 { throw e }
                catch where isNetworkFailure(error) { throw error }   // no network in the middle of the search: the whole read is offline, the saved list and the account list stay
                catch { return AccountAnswer(status: 0, address: nil) }   // anything else past index 0: no more accounts, not an error
            }
            accounts = found.accounts.map { (info($0.address, lists[$0.index] ?? [:]), $0.index) }
            if accounts.count == 1 { accounts[0].info = zero }
            reg.setAccounts(accounts.map { $0.info }, indexes: Dictionary(accounts.map { ($0.info.address, $0.index) }, uniquingKeysWith: { a, _ in a }))
        }

        let iso = ISO8601DateFormatter()
        let dayFmt = DateFormatter()
        dayFmt.locale = Locale(identifier: "en_US_POSIX"); dayFmt.dateFormat = "yyyy-MM-dd"
        func parse(_ o: [String: Any]) -> (Date, Bool)? {
            if let dt = o["dateTime"] as? String, let d = iso.date(from: dt) { return (d, false) }
            if let ds = o["date"] as? String, let d = dayFmt.date(from: ds) { return (d, true) }
            return nil
        }
        let utc = ISO8601DateFormatter()
        var out: [Event] = []
        for (acct, authIndex) in accounts {
          var signedOut = false
          for cal in acct.calendars {
            // ticked calendars only (REQ-ACC-05); an account without a known address behaves as before: Google's own tick
            guard acct.address.isEmpty ? cal.googleSelected : CalendarChoices.shared.isTicked(acct.address, cal.id) else { continue }
            if signedOut { break }
            let id = cal.id
            var pageToken: String?
            repeat {
                var url = "https://clients6.google.com/calendar/v3/calendars/\(pctEncode(id))/events?singleEvents=true&orderBy=startTime&maxResults=250"
                url += "&timeMin=\(pctEncode(utc.string(from: from)))&timeMax=\(pctEncode(utc.string(from: to)))"
                if let p = pageToken { url += "&pageToken=\(pctEncode(p))" }
                let (status, page) = try sessionGET(url, key: key, ck, authuser: authIndex)
                if authIndex > 0, status == 401 || status == 403 { signedOut = true; reg.invalidate(); break }   // that account signed out: its lists are read again next time
                guard status == 200 else { throw LiveError(kind: .http, status: status, detail: "events") }
                for it in page["items"] as? [[String: Any]] ?? [] {
                    if (it["status"] as? String) == "cancelled" || (it["eventType"] as? String) == "workingLocation" { continue }
                    var origin = EventOrigin(calendarID: id, calendarName: cal.name, calendarColor: cal.color, account: acct.address)
                    if let me = (it["attendees"] as? [[String: Any]])?.first(where: { ($0["self"] as? Bool) == true }),
                       let r = Response(rawValue: (me["responseStatus"] as? String) ?? "") { origin.response = r }   // a declined copy is kept here and dropped by applyCalendarChoices
                    origin.organizerIsSelf = ((it["organizer"] as? [String: Any])?["self"] as? Bool) == true
                    origin.eventType = (it["eventType"] as? String) ?? "default"
                    guard let s = (it["start"] as? [String: Any]).flatMap(parse), let e = (it["end"] as? [String: Any]).flatMap(parse) else { continue }
                    let loc = (it["location"] as? String) ?? ""
                    var join: URL? = (it["hangoutLink"] as? String).flatMap { URL(string: $0) }
                    if join == nil, let eps = (it["conferenceData"] as? [String: Any])?["entryPoints"] as? [[String: Any]] {
                        join = eps.first { ($0["entryPointType"] as? String) == "video" }.flatMap { ($0["uri"] as? String).flatMap { URL(string: $0) } }
                    }
                    if join == nil { join = findJoinURL(in: loc + "\n" + ((it["description"] as? String) ?? "")) }
                    let attachments = (it["attachments"] as? [[String: Any]] ?? []).compactMap { a -> (title: String, url: String)? in
                        guard let u = a["fileUrl"] as? String else { return nil }
                        return (title: (a["title"] as? String) ?? "", url: u)
                    }
                    let links = extractLinks(description: (it["description"] as? String) ?? "", location: loc, attachments: attachments)
                    out.append(Event(uid: (it["iCalUID"] as? String) ?? (it["id"] as? String) ?? UUID().uuidString,
                                     title: (it["summary"] as? String) ?? "(No title)", start: s.0, end: e.0, allDay: s.1,
                                     joinURL: join, location: loc, source: name,
                                     pageURL: eventPageURL(htmlLink: it["htmlLink"] as? String, start: s.0),
                                     links: links, origin: origin))
                }
                pageToken = page["nextPageToken"] as? String
            } while pageToken != nil
          }
        }
        return out
    }
}
