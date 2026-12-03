import Cocoa

// Test and debugging tables for browsing: what a click opens, where a link goes, what happens in each window state.
// Everything here is read-only: nothing is opened, started or stopped.

enum BrowseTables {
    /// `CalendarDesk --week-view-table`: the page a row opens, for event ids and start times that are easy to get wrong.
    static func weekViews() -> [String] {
        let cal = Calendar.current
        func iso(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }
        func local(_ y: Int, _ m: Int, _ d: Int) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d))! }   // an all-day event starts at local midnight
        let base = "https://www.google.com/calendar/event?eid="
        let cases: [(String, String?, Date)] = [
            ("normal event", base + "NWFiY2RlZjEyMyB1c2VyQGV4YW1wbGUuY29t", iso("2026-12-01T09:45:00+07:00")),
            ("all-day event", base + "YWxsZGF5MTIzIHVzZXJAZXhhbXBsZS5jb20", local(2026, 12, 2)),
            ("starts before midnight, ends after", base + "bmlnaHQxMjMgdXNlckBleGFtcGxlLmNvbQ", iso("2026-12-01T23:00:00+07:00")),
            ("recurring, first instance", base + "cmVjdXJfMjAyNjEyMDFUMDI0NTAwWiB1c2VyQGV4YW1wbGUuY29t", iso("2026-12-01T09:45:00+07:00")),
            ("recurring, next instance", base + "cmVjdXJfMjAyNjEyMDhUMDI0NTAwWiB1c2VyQGV4YW1wbGUuY29t", iso("2026-12-08T09:45:00+07:00")),
            ("id with spaces, symbols and accents", base + "a%2Bb%2Fc%3D%20%C3%A9%C3%BC%26x%3Fy", iso("2026-12-01T09:45:00+07:00")),
            ("id with Vietnamese letters", base + "%E1%BB%8Dp%E1%BA%A3n_%C4%91%E1%BB%8Bnh", iso("2026-12-01T09:45:00+07:00")),
            ("the first of the year", base + "bmV3eWVhcg", iso("2027-01-01T00:00:00+07:00")),
            ("same instant, late evening in Los Angeles", base + "bGF0ZQ", iso("2026-12-02T14:30:00+07:00")),
            ("no id in the link", "https://www.google.com/calendar/event", iso("2026-12-01T09:45:00+07:00")),
            ("empty id", base, iso("2026-12-01T09:45:00+07:00")),
            ("no link at all (private address)", nil, iso("2026-12-01T09:45:00+07:00")),
        ]
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm"
        return cases.map { name, link, start in
            let url = eventPageURL(htmlLink: link, start: start) ?? weekViewURL(eid: nil, start: start)
            return "\(name) | starts \(f.string(from: start)) (\(cal.timeZone.identifier)) | \(url?.absoluteString ?? "NO URL")"
        }
    }

    /// `CalendarDesk --link-routes`: where each kind of link goes, and which links get a Join button.
    static func linkRoutes() -> [String] {
        var out = ["# links of an event (documents, pages): where a click goes"]
        let links = [
            "https://docs.google.com/document/d/abc/edit", "https://drive.google.com/file/d/abc/view", "https://sheets.google.com/x",
            "https://meet.google.com/aaa-bbbb-ccc", "https://g.co/meet/x", "https://lh3.googleusercontent.com/a",
            "https://github.com/org/repo", "https://www.notion.so/page", "https://example.com/a?b=c", "http://example.com/plain",
            "https://google.com.evil.example/x", "https://notgoogle.com/x", "https://evilgoogle.com/x", "https://GOOGLE.com/UPPER",
            "javascript:alert(1)", "JavaScript:alert(1)", "file:///etc/passwd", "data:text/html,hi", "ftp://example.com/x",
            "mailto:a@example.com", "tel:+84123456789", "zoommtg://zoom.us/join?confno=1", "slack://channel?id=1", "https:///nohost", "https://",
            "example.com/no-scheme", "https://example.com/" + String(repeating: "a", count: longestLink),
            "https://docs.google.com/document/d/" + String(repeating: "b", count: 3000),
        ]
        for l in links {
            let shown = l.count > 60 ? String(l.prefix(40)) + "… (\(l.count) characters)" : l
            let route = URL(string: l).map { linkRoute($0).rawValue } ?? "refuse (not a valid address)"
            out.append("\(shown) -> \(route)")
        }
        out.append("empty text -> " + (URL(string: "").map { linkRoute($0).rawValue } ?? "refuse (not a valid address)"))
        out.append("# call links: which pages get a Join button, and where Join goes")
        let calls = [
            "https://meet.google.com/aaa-bbbb-ccc", "https://us02web.zoom.us/j/123456789?pwd=abc", "https://zoom.us/j/1", "https://teams.microsoft.com/l/meetup-join/x",
            "https://teams.live.com/meet/1", "https://acme.webex.com/meet/x", "https://whereby.com/room", "https://gotomeet.me/x",
            "https://zoom.us.evil.example/j/1", "https://evilzoom.us/j/1", "https://example.com/call", "https://slack.com/huddle/x", "https://calendar.google.com/calendar/event?eid=x",
        ]
        for c in calls {
            let u = URL(string: c)!
            out.append("\(c) -> " + (isJoinURL(u) ? "Join button, opens: \(linkRoute(u).rawValue)" : "no Join button"))
        }
        out.append("# a Join link is found in this text: " + (findJoinURL(in: "Agenda\nJoin: https://zoom.us/j/55. Notes https://example.com/x") ?? URL(string: "none")!).absoluteString)
        out.append("# first call link wins: " + (findJoinURL(in: "https://example.com https://teams.microsoft.com/l/a https://meet.google.com/b") ?? URL(string: "none")!).absoluteString)
        return out
    }

    /// `CalendarDesk --join-table`: for each event of the day of NEXTCAL_NOW (from the test calendar), what the Join button says and the
    /// address it opens, and the document links the event keeps (a document link must never become a Join button).
    static func joinTable() -> [String] {
        let day = Calendar.current.startOfDay(for: now())
        let events = (loadEvents(from: day, to: day.addingTimeInterval(86400)).events ?? []).sorted { $0.start < $1.start }
        return events.map { e in
            let join = e.joinURL.map { "Join \(callServiceName($0)) -> \($0.absoluteString)" } ?? "no Join button"
            let docs = e.links.isEmpty ? "" : " | links: " + e.links.map { $0.url.absoluteString }.joined(separator: ", ")
            return "\(e.title): \(join)\(docs)"
        }
    }

    /// `CalendarDesk --open-table`: what "open in the Calendar app" does for every state of the machine.
    static func openTable() -> [String] {
        func win(_ w: Double, _ h: Double, onscreen: Bool?, pid: Int = 7) -> [String: Any] {
            var d: [String: Any] = [kCGWindowOwnerPID as String: pid, kCGWindowLayer as String: 0, kCGWindowAlpha as String: 1.0,
                                    kCGWindowBounds as String: CGRect(x: 0, y: 0, width: w, height: h).dictionaryRepresentation]
            if let o = onscreen { d[kCGWindowIsOnscreen as String] = o }
            return d
        }
        var out = ["# installed or not: where a page goes (site = the Calendar app is set up, connector = firefoxpwa is installed)"]
        for (site, bin) in [(true, true), (true, false), (false, true), (false, false)] {
            out.append("site=\(site) connector=\(bin): \(calendarOpenRoute(hasSite: site, hasConnector: bin).rawValue == "app" ? "the Calendar app" : "the default browser (the page, or calendar.google.com)")")
        }
        out.append("# the Calendar app is installed: what happens in each state of its window")
        let states: [(String, Bool, [[String: Any]])] = [
            ("not running", false, []),
            ("running, window on screen", true, [win(1200, 800, onscreen: true)]),
            ("running, window minimised", true, [win(1200, 800, onscreen: nil)]),
            ("running, window on another desktop", true, [win(1200, 800, onscreen: nil)]),
            ("running, window closed (process alive, leftover window)", true, [win(1200, 800, onscreen: nil)]),
            ("running, no window-sized window at all", true, [win(1800, 39, onscreen: true)]),
            ("running, only another app's window", true, [win(1200, 800, onscreen: true, pid: 99)]),
        ]
        for (name, running, list) in states {
            for hasURL in [true, false] {
                let label = "\(name), \(hasURL ? "with a page" : "bring to front")"
                if !running {
                    let sp = calendarStartPlan(hasURL: hasURL)
                    out.append("\(label): " + (sp.launch ? "start the app\(hasURL ? " on that page" : "")" : "do not start") + "; stop nothing" + (sp.activateWhenUp ? "; once its window is on screen, bring it to the front" : ""))
                    continue
                }
                let st = calendarWindowState(list, pid: 7), p = calendarAppPlan(st, hasURL: hasURL)
                var steps: [String] = []
                if p.stopFirst { steps.append("stop the app (it has no window), then start it") }
                else {
                    if p.launchAlways { steps.append("ask the running app to open \(hasURL ? "the page in a new tab" : "a window")") }
                    steps.append("bring it to the front")
                    if p.recheckAfter { steps.append("after 2 seconds, if there is still no window at all, restart it") }
                }
                out.append("\(label) [\(st.rawValue)]: " + steps.joined(separator: "; "))
            }
        }
        out.append("# starting the Calendar app: through its own app (own icon in the Dock) when the app file exists")
        for (has, url) in [(true, true), (true, false), (false, true), (false, false)] {
            let c = calendarColdStart(hasAppFile: has, hasURL: url)
            out.append("app file \(has ? "present" : "missing"), \(url ? "with a page" : "bring to front"): " + (c.viaApp ? "open the app (Dock shows its own icon)" : "firefoxpwa --direct-launch (Dock shows the Firefox logo)") + (c.pageAfterStart ? "; then open the page as a new tab" : ""))
        }
        out.append("# the command that talks to the running Calendar app")
        out.append("with a page: firefoxpwa " + calendarLaunchArguments(siteID: "SITE", url: URL(string: "https://docs.google.com/document/d/abc")).joined(separator: " "))
        out.append("without a page: firefoxpwa " + calendarLaunchArguments(siteID: "SITE", url: nil).joined(separator: " "))
        return out
    }
}
