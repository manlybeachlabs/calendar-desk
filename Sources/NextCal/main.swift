import Cocoa

// NextCal: a menu bar companion for Google Calendar (see README.md).
//
// Command line (for tests and debugging):
//   nextcal --dump            print the events of today and the next two days, then exit
//   nextcal --menu            print the menu bar title and menu as text, then exit
//   nextcal --open-calendar [url]   exercise the "open in the Calendar app" logic, then exit
//
// Environment (tests): NEXTCAL_ICS_FILE=<path or url> uses only that ICS source,
//                      NEXTCAL_NOW=<ISO 8601> fakes the current time, NEXTCAL_TZ=<zone id> fixes the time zone, NEXTCAL_DEBUG=1 logs the status item frame.

if let tz = ProcessInfo.processInfo.environment["NEXTCAL_TZ"], let zone = TimeZone(identifier: tz) { NSTimeZone.default = zone }   // tests: fixed time zone

if CommandLine.arguments.contains("--dump") {
    let (from, to) = window()
    let r = loadEvents(from: from, to: to)
    for e in r.errors { print("error: \(e)") }
    print("source: \(r.source ?? "none"), events: \(r.events?.count ?? 0)")
    let df = DateFormatter(); df.dateFormat = "EEE yyyy-MM-dd HH:mm"
    let tf = DateFormatter(); tf.dateFormat = "HH:mm"
    for e in r.events ?? [] {
        let when = e.allDay ? df.string(from: e.start).prefix(14) + "all-day" : df.string(from: e.start) + "-" + tf.string(from: e.end)
        print("\(when)  \(e.title)" + (e.joinURL.map { "  [join: \($0.host ?? "?")]" } ?? ""))
        for l in e.links { print("    - \(l.title) <\(l.url.host ?? "")> (\(l.symbol))") }
    }
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate

if let i = CommandLine.arguments.firstIndex(of: "--open-calendar") {
    let url = CommandLine.arguments.dropFirst(i + 1).first.flatMap { URL(string: $0) }
    openInCalendarApp(url)
    RunLoop.current.run(until: Date().addingTimeInterval(6))
    exit(0)
}
if CommandLine.arguments.contains("--menu") {
    let (from, to) = window()
    let r = loadEvents(from: from, to: to)
    if let ev = r.events { delegate.events = ev; delegate.lastUpdated = now(); delegate.source = r.source }
    delegate.lastError = r.errors.isEmpty ? nil : r.errors.joined(separator: "; ")
    delegate.updateTitle()
    delegate.rebuild()
    print("TITLE:\(delegate.item.button?.title ?? "")")
    for m in delegate.menu.items {
        if m.isSeparatorItem { print("  ------"); continue }
        let key = m.keyEquivalent.isEmpty ? "" : "   [⌘\(m.keyEquivalent)]"
        let join = (m.representedObject as? EventLinks)?.join != nil && m.view != nil ? "   [Join button]" : ""
        print("  " + String(repeating: "  ", count: m.indentationLevel / 2) + m.title + key + join)
    }
    exit(0)
}
app.run()
