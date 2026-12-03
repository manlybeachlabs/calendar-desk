import Foundation

// Contract between the reminders and the accounts work (spec docs/spec-reminders-accounts.md).
// The accounts work fills these in; the reminders work only calls them.

/// Links carry the account by address, never by index (REQ-ACC-08). Only when the event's account is known and the Calendar window holds
/// more than one account; with one account every link is exactly as before.
private func accountLinksApply(_ e: Event) -> Bool { !e.account.isEmpty && CalendarRegistry.shared.accountCount >= 2 }

private func withAuthUser(_ url: URL, _ address: String, dropIndex: Bool) -> URL {
    guard var c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
    if dropIndex { c.path = c.path.replacingOccurrences(of: "/calendar/u/0/", with: "/calendar/") }   // never /u/<index>/
    var items = (c.queryItems ?? []).filter { $0.name != "authuser" }
    items.append(URLQueryItem(name: "authuser", value: address))
    c.queryItems = items
    return c.url ?? url
}

/// The Join address of a meeting; for Google Meet with `authuser=<address>` of the meeting's account (REQ-ACC-08).
func accountJoinURL(_ e: Event) -> URL? {
    guard let u = e.joinURL else { return nil }
    guard accountLinksApply(e), (u.host ?? "").lowercased() == "meet.google.com" else { return u }
    return withAuthUser(u, e.account, dropIndex: false)
}
/// The event page in the Calendar window, with the meeting's account (REQ-ACC-08).
func accountPageURL(_ e: Event) -> URL? {
    guard accountLinksApply(e) else { return e.pageURL }
    guard let base = e.pageURL ?? weekViewURL(eid: nil, start: e.start) else { return nil }
    return withAuthUser(base, e.account, dropIndex: true)
}

/// Keeps only meetings of ticked calendars and merges the same meeting seen on two accounts (REQ-ACC-05, REQ-ACC-09).
/// Declined meetings never show (but count while choosing the account: a copy accepted elsewhere wins). Sorted by start.
func applyCalendarChoices(_ events: [Event]) -> [Event] {
    let choices = CalendarChoices.shared
    let reg = CalendarRegistry.shared
    func rank(_ r: Response) -> Int {
        switch r { case .accepted: return 5; case .tentative: return 4; case .needsAction: return 3; case .none: return 2; case .declined: return 1 }
    }
    // the better copy: answer (accepted, tentative, not answered, no attendee entry), then the organizer's, then Settings order
    func beats(_ a: Event, _ b: Event) -> Bool {
        if rank(a.response) != rank(b.response) { return rank(a.response) > rank(b.response) }
        if a.origin.organizerIsSelf != b.origin.organizerIsSelf { return a.origin.organizerIsSelf }
        return reg.order(of: a.account) < reg.order(of: b.account)
    }
    var order: [String] = []
    var best: [String: Event] = [:]
    for e in events where e.account.isEmpty || e.calendarID.isEmpty || choices.isTicked(e.account, e.calendarID) {
        let k = e.meetingKey
        if let cur = best[k] { if beats(e, cur) { best[k] = e } } else { best[k] = e; order.append(k) }
    }
    return order.compactMap { best[$0] }.filter { $0.response != .declined }.sorted { $0.start < $1.start }
}
