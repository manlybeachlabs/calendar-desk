import Foundation

// MARK: - Event building

func findJoinURL(in text: String) -> URL? {
    guard let re = try? NSRegularExpression(pattern: "https?://[^\\s<>\"\\\\]+") else { return nil }
    let ns = text as NSString
    let urls: [URL] = re.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap {
        var s = ns.substring(with: $0.range)
        while let l = s.last, ".,)>;".contains(l) { s.removeLast() }
        return URL(string: s)
    }
    return urls.first { isJoinHost(($0.host ?? "").lowercased()) }
}

/// `origin` carries the calendar and the account the file stands for (fake accounts, NEXTCAL_ICS_FILES). With an account address, the
/// person's own answer is the PARTSTAT of the ATTENDEE with that `mailto:` address, ORGANIZER with it means organizerIsSelf.
/// Google's event type comes from `X-GOOGLE-EVENT-TYPE` (default, focusTime, outOfOffice, workingLocation); a test file may also use `X-NEXTCAL-EVENT-TYPE`.
func buildEvents(_ raws: [RawEvent], from: Date, to: Date, source: String, origin base: EventOrigin = EventOrigin()) -> [Event] {
    var overridden: [String: Set<TimeInterval>] = [:]
    for r in raws {
        if let uid = r["UID"]?.first?.value, let rid = r["RECURRENCE-ID"]?.first, let d = parseDate(rid) {
            overridden[uid, default: []].insert(d.date.timeIntervalSince1970)
        }
    }
    var out: [Event] = []
    for r in raws {
        if r["STATUS"]?.first?.value.uppercased() == "CANCELLED" { continue }
        guard let sp = r["DTSTART"]?.first, let s = parseDate(sp) else { continue }
        let uid = r["UID"]?.first?.value ?? UUID().uuidString
        let title = unescape(r["SUMMARY"]?.first?.value ?? "(No title)")
        let loc = unescape(r["LOCATION"]?.first?.value ?? "")
        let blob = ["X-GOOGLE-CONFERENCE", "LOCATION", "URL", "DESCRIPTION"]
            .compactMap { r[$0]?.first?.value }.map(unescape).joined(separator: "\n")
        let join = findJoinURL(in: blob)
        let links = extractLinks(description: ["DESCRIPTION", "URL"].compactMap { r[$0]?.first?.value }.map(unescape).joined(separator: "\n"),
                                 location: loc,
                                 attachments: (r["ATTACH"] ?? []).map { (title: $0.params["FILENAME"] ?? "", url: $0.value) })
        var origin = base
        if let t = (r["X-GOOGLE-EVENT-TYPE"] ?? r["X-NEXTCAL-EVENT-TYPE"])?.first?.value, !t.isEmpty { origin.eventType = t }
        if !base.account.isEmpty {
            let me = base.account.lowercased()
            func address(_ p: Prop) -> String { var v = p.value.lowercased(); if v.hasPrefix("mailto:") { v.removeFirst(7) }; return v }
            if let a = (r["ATTENDEE"] ?? []).first(where: { address($0) == me }) {
                switch (a.params["PARTSTAT"] ?? "").uppercased() {
                case "ACCEPTED": origin.response = .accepted
                case "TENTATIVE": origin.response = .tentative
                case "DECLINED": origin.response = .declined
                default: origin.response = .needsAction
                }
            }
            if let o = r["ORGANIZER"]?.first, address(o) == me { origin.organizerIsSelf = true }
        }
        var end = s.allDay ? s.date.addingTimeInterval(86400) : s.date
        if let ep = r["DTEND"]?.first, let e = parseDate(ep) { end = e.date }
        let duration = end.timeIntervalSince(s.date)
        func make(_ st: Date) -> Event {
            Event(uid: uid, title: title, start: st, end: st.addingTimeInterval(duration), allDay: s.allDay,
                  joinURL: join, location: loc, source: source, links: links, origin: origin)
        }
        if let rr = r["RRULE"]?.first, r["RECURRENCE-ID"] == nil {
            let rule = parseRRule(rr.value, dtstartParams: sp.params)
            var ex = Set<TimeInterval>()
            for e in r["EXDATE"] ?? [] {
                for v in e.value.split(separator: ",") {
                    var q = e; q.value = String(v)
                    if let d = parseDate(q) { ex.insert(d.date.timeIntervalSince1970) }
                }
            }
            let skip = overridden[uid] ?? []
            for st in expand(start: s.date, tz: s.tz, rule: rule, until: to) {
                if st.addingTimeInterval(duration) <= from { continue }
                let t = st.timeIntervalSince1970
                if ex.contains(t) || skip.contains(t) { continue }
                out.append(make(st))
            }
        } else if s.date < to && end > from {
            out.append(make(s.date))
        }
    }
    return out
}

