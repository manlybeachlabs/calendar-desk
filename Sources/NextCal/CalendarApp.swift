import Cocoa

// MARK: - Opening things in the Calendar app (never the default browser)

/// Week view on the event's day; with `eid` the event is pre-selected and its details popup opens.
func weekViewURL(eid: String?, start: Date) -> URL? {
    let c = Calendar.current.dateComponents([.year, .month, .day], from: start)
    guard let y = c.year, let m = c.month, let d = c.day else { return nil }
    return URL(string: "https://calendar.google.com/calendar/u/0/r/week/\(y)/\(m)/\(d)" + (eid.map { "?eid=" + pctEncode($0) } ?? ""))
}

func runningPID(siteID: String) -> pid_t? {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
    p.arguments = ["-f", "firefox --class FFPWA-\(siteID)"]
    let pipe = Pipe(); p.standardOutput = pipe
    do { try p.run() } catch { return nil }
    p.waitUntilExit()
    return String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        .split(separator: "\n").compactMap { pid_t($0) }.first
}

func hasWindow(pid: pid_t) -> Bool {
    guard let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] else { return false }
    return list.contains { w in
        guard (w[kCGWindowOwnerPID as String] as? Int) == Int(pid), (w[kCGWindowLayer as String] as? Int) == 0,
              (w[kCGWindowIsOnscreen as String] as? Bool) == true,   // a closed window leaves invisible leftovers behind
              let b = w[kCGWindowBounds as String], let r = CGRect(dictionaryRepresentation: b as! CFDictionary) else { return false }
        return r.width > 200 && r.height > 200
    }
}

/// url == nil: bring the existing Calendar window to the front (or start the app if it is not running).
/// url != nil: open that page inside the running Calendar app (new tab; firefoxpwa.launchType = 1 in the app's profile).
func openInCalendarApp(_ url: URL?) {
    let bins = ["/opt/homebrew/bin/firefoxpwa", "/usr/local/bin/firefoxpwa"]
    guard let site = calendarSite(), let bin = bins.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
        // firefoxpwa is missing or the app is not set up: open the app bundle if there is one, the web page as the last resort
        let bundle = URL(fileURLWithPath: NSHomeDirectory() + "/Applications/\(calendarSite()?.name ?? "Calendar").app")
        NSWorkspace.shared.open(FileManager.default.fileExists(atPath: bundle.path) ? bundle : (url ?? URL(string: "https://calendar.google.com")!))
        return
    }
    func activate(_ pid: pid_t) { NSRunningApplication(processIdentifier: pid)?.activate(options: [.activateAllWindows]) }
    DispatchQueue.global(qos: .userInitiated).async {
        var pid = runningPID(siteID: site.id)
        if let p = pid, !hasWindow(pid: p) {
            // The process is alive but has no window; firefoxpwa cannot open one again, so restart it (nothing is lost: no window).
            kill(p, SIGTERM)
            for _ in 0..<40 where runningPID(siteID: site.id) != nil { Thread.sleep(forTimeInterval: 0.1) }
            pid = nil
        }
        if url == nil, let p = pid { DispatchQueue.main.async { activate(p) }; return }
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: bin)
        // --direct-launch talks to the running instance itself; plain `site launch` goes through LaunchServices and times out.
        proc.arguments = ["site", "launch", "--direct-launch", site.id] + (url.map { ["--url", $0.absoluteString] } ?? [])
        proc.standardOutput = FileHandle.nullDevice; proc.standardError = FileHandle.nullDevice
        try? proc.run()
        if let p = pid { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { activate(p) } }
    }
}

/// Google pages (Docs, Drive, ...) open in the Calendar app, which is already signed in; other sites use the default browser.
func openLinkURL(_ url: URL) {
    if isGoogleHost((url.host ?? "").lowercased()) { openInCalendarApp(url) } else { NSWorkspace.shared.open(url) }
}

final class EventLinks: NSObject {
    let join: URL?; let page: URL?
    init(join: URL?, page: URL?) { self.join = join; self.page = page }
}

