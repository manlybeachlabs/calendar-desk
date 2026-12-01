import Foundation

// Providers in priority order. The first one that succeeds wins; the ICS address is only a fallback.
// (They are not merged: a stale ICS feed would bring back events already deleted in Google.)
// NEXTCAL_ICS_FILE forces ICS-only, which keeps tests deterministic.
func makeProviders() -> [EventProvider] {
    var p: [EventProvider] = []
    if ProcessInfo.processInfo.environment["NEXTCAL_ICS_FILE"] == nil, calendarProfileDir() != nil { p.append(BrowserSessionProvider()) }
    if let s = Config.icsSource() { p.append(ICSProvider(source: s)) }
    return p
}

struct LoadResult { var events: [Event]?; var source: String?; var errors: [String] }

func loadEvents(from: Date, to: Date) -> LoadResult {
    var errors: [String] = []
    for p in makeProviders() {
        do { return LoadResult(events: mergeEvents([try p.fetch(from: from, to: to)]), source: p.name, errors: errors) }
        catch { errors.append("\(p.name): \(error.localizedDescription)") }
    }
    return LoadResult(events: nil, source: nil, errors: errors)
}

func window() -> (Date, Date) {
    let start = Calendar.current.startOfDay(for: now())
    return (start, Calendar.current.date(byAdding: .day, value: 3, to: start)!)
}

