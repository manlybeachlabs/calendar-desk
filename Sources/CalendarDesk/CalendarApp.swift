import Cocoa

// MARK: - Opening things in the Calendar app (never the default browser)

/// Week view on the event's day; with `eid` the event is pre-selected and its details popup opens.
func weekViewURL(eid: String?, start: Date) -> URL? {
    let c = Calendar.current.dateComponents([.year, .month, .day], from: start)
    guard let y = c.year, let m = c.month, let d = c.day else { return nil }
    return URL(string: "https://calendar.google.com/calendar/u/0/r/week/\(y)/\(m)/\(d)" + (eid.map { "?eid=" + pctEncode($0) } ?? ""))
}

/// The page of one event inside the Calendar app, from the `htmlLink` Google returns (its `eid` query item is already an opaque id).
/// Every instance of a recurring event has its own `eid`, so each row opens its own instance. nil when the link has no `eid`.
func eventPageURL(htmlLink: String?, start: Date) -> URL? {
    guard let eid = htmlLink.flatMap({ URLComponents(string: $0)?.queryItems?.first { $0.name == "eid" }?.value }), !eid.isEmpty else { return nil }
    return weekViewURL(eid: eid, start: start)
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

/// What the window list says about the Calendar app's windows.
enum CalendarWindowState: String {
    case visible   // a real window is on screen
    case possible  // a window-sized, opaque window exists but is not on screen: minimised, on another desktop, OR the invisible leftover of a closed window
    case none      // nothing window-sized at all
}

/// Pure: classifies one app's windows from `CGWindowListCopyWindowInfo([.optionAll])` dictionaries.
/// What was measured (a running Calendar app on macOS, read-only list): a window that is not on screen has no `kCGWindowIsOnscreen`
/// key at all, whether it is minimised, on another desktop or a leftover; alpha is 1, the store type and sharing state are the same,
/// and the name is empty for all of them (names need the Screen Recording permission). Nothing in the list tells a minimised window
/// from a closed one's leftover, so "not on screen" is only ever `possible`, and `calendarAppPlan` never kills for it.
/// Ignored on purpose: other layers (menus, helpers), alpha 0, and anything 200 points or smaller in either direction (helper strips).
func calendarWindowState(_ windows: [[String: Any]], pid: Int) -> CalendarWindowState {
    var state = CalendarWindowState.none
    for w in windows {
        guard (w[kCGWindowOwnerPID as String] as? Int) == pid, (w[kCGWindowLayer as String] as? Int) == 0,
              ((w[kCGWindowAlpha as String] as? Double) ?? 1) > 0,
              let b = w[kCGWindowBounds as String], let r = CGRect(dictionaryRepresentation: b as! CFDictionary),
              r.width > 200, r.height > 200 else { continue }
        if (w[kCGWindowIsOnscreen as String] as? Bool) == true { return .visible }
        state = .possible
    }
    return state
}

func calendarWindowState(pid: pid_t) -> CalendarWindowState {
    guard let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] else { return .possible }   // cannot tell: never kill
    return calendarWindowState(list, pid: Int(pid))
}

struct CalendarAppPlan: Equatable {
    var stopFirst: Bool       // SIGTERM the running app before launching (only when it has no window at all)
    var launchAlways: Bool    // ask the running app to open the page / a window even without a URL
    var recheckAfter: Bool    // look again after the attempt; stop and restart only if nothing is found at all
}

/// Pure decision. Never stops an app that may still have a window (minimised, another desktop): it is activated and asked to open
/// the page; only when nothing window-sized exists, before or after that attempt, is it restarted.
func calendarAppPlan(_ state: CalendarWindowState, hasURL: Bool) -> CalendarAppPlan {
    switch state {
    case .visible:  return CalendarAppPlan(stopFirst: false, launchAlways: hasURL, recheckAfter: false)
    case .possible: return CalendarAppPlan(stopFirst: false, launchAlways: true, recheckAfter: true)
    case .none:     return CalendarAppPlan(stopFirst: true, launchAlways: true, recheckAfter: false)
    }
}

/// Where a request to open the Calendar app goes, given what is installed. Pure.
/// Without the Calendar app or its connector (firefoxpwa) nothing can take a page or a window, so the default browser gets it
/// (the page itself, or calendar.google.com when there is none): the click is never lost.
enum CalendarOpenRoute: String { case app, browser }
func calendarOpenRoute(hasSite: Bool, hasConnector: Bool) -> CalendarOpenRoute { hasSite && hasConnector ? .app : .browser }

/// How the Calendar app is STARTED when it is not running. Started through its own app (`open "<name>.app"`, as the Dock or Finder would),
/// macOS shows the app's own name and date icon in the Dock and the menu bar. Started with `--direct-launch` the Firefox engine runs
/// by itself and the Dock shows the Firefox logo. So a cold start always goes through the app when it exists; a page asked for at the
/// same moment is handed to the running app a moment later (new tab). `--direct-launch` stays for talking to an app that already runs,
/// and as the fallback when the app file is missing.
struct CalendarColdStart: Equatable {
    var viaApp: Bool          // start with `open <the app>` so the Dock shows its own icon
    var pageAfterStart: Bool  // then hand the requested page to the running app (new tab)
}
/// Pure. The page a cold start of the Calendar app opens by itself (its start page): asking for it again would add a second tab.
func calendarURLIsStartPage(_ url: URL?) -> Bool {
    guard let u = url, u.host == "calendar.google.com", (u.query ?? "").isEmpty, (u.fragment ?? "").isEmpty else { return false }
    return ["", "/", "/calendar", "/calendar/", "/calendar/r", "/calendar/u/0/r", "/calendar/u/0/r/"].contains(u.path)
}

func calendarColdStart(hasAppFile: Bool, hasURL: Bool) -> CalendarColdStart {
    CalendarColdStart(viaApp: hasAppFile, pageAfterStart: hasAppFile && hasURL)
}

/// Pure. A cold start happens only when no Calendar process runs, and then always: a `lock` / `.parentlock` file left in the profile by
/// a killed app is no reason to wait or to ask (Firefox clears a stale lock itself). While a process runs, never start a second copy.
func calendarMayStartCold(processRuns: Bool, lockFileExists: Bool) -> Bool { !processRuns }

/// Set when the window was not on screen 15 seconds after a start (the status line of the Welcome / Settings window can read it).
enum CalendarApp {
    static let windowDeadline = 15.0
    private static let flag = NSLock()
    private static var failed = false
    static var lastOpenFailed: Bool { flag.lock(); defer { flag.unlock() }; return failed }
    static func setOpenFailed(_ v: Bool) { flag.lock(); failed = v; flag.unlock() }
}

/// The app file firefoxpwa wrote for the Calendar app (`~/Applications/<name>.app`), nil when it is not there.
func calendarAppFile(name: String) -> URL? {
    let u = Config.appsDir.appendingPathComponent("\(name).app")
    return FileManager.default.fileExists(atPath: u.appendingPathComponent("Contents/Info.plist").path) ? u : nil
}

/// The arguments of `firefoxpwa` that talk to the running instance (a new tab) or start the app.
/// `allowDowngrade` (a start, not a talk to a running window): the profile may last have been used by the newer engine of Calendar Desk.
func calendarLaunchArguments(siteID: String, url: URL?, allowDowngrade: Bool = false) -> [String] {
    ["site", "launch", "--direct-launch", siteID] + (url.map { ["--url", $0.absoluteString] } ?? []) + (allowDowngrade ? ["--", "--allow-downgrade"] : [])
}

/// url == nil: bring the existing Calendar window to the front (or start the app if it is not running).
/// url != nil: open that page inside the running Calendar app (new tab; firefoxpwa.launchType = 1 in the app's profile).
/// Every request goes through the gate (LaunchGate.swift): one start at a time, the same page once within 2 seconds.
/// `completion` runs when the request is finished (the command line mode waits for it).
func openInCalendarApp(_ url: URL?, completion: (() -> Void)? = nil) {
    if let log = openLogFile() { appendOpenLog("calendar-app " + (url?.absoluteString ?? "(bring to front)"), to: log); completion?(); return }   // tests: record instead of opening
    guard calendarOpenRoute(hasSite: calendarSite() != nil, hasConnector: firefoxPWAPath() != nil) == .app, let site = calendarSite(), let bin = firefoxPWAPath() else {
        if let url = url, !gateAllowsExternal(url.absoluteString) { completion?(); return }
        NSWorkspace.shared.open(url ?? URL(string: "https://calendar.google.com")!)
        completion?(); return
    }
    func activate(_ pid: pid_t) { NSRunningApplication(processIdentifier: pid)?.activate(options: [.activateAllWindows]) }
    DispatchQueue.global(qos: .userInitiated).async {
        func windowUp() -> Bool { runningPID(siteID: site.id).map { calendarWindowState(pid: $0) == .visible } ?? false }
        func launch(cold: Bool = false) {
            if cold { CalendarAppName.ensure() }   // not running: it may be renamed to the product's name first
            let appName = calendarSite()?.name ?? site.name
            // the start page is what the app opens by itself: asking for it too would open it twice (two tabs at the first sign-in)
            let appFile = calendarAppFile(name: appName)
            // the app file's starter, when it is ours, opens Calendar Desk: using it from here would loop
            let start = calendarColdStart(hasAppFile: appFile != nil && !Engine.starterIsOurs(appFile!), hasURL: url != nil && !calendarURLIsStartPage(url))
            if cold, Engine.coldRouteUsesEngine() || appFile.map(Engine.starterIsOurs) == true, let s = calendarSite() {
                Engine.coldStart(site: s, bin: bin, url: url)   // the engine, or firefoxpwa's own start when it is not usable
                return
            }
            if cold, start.viaApp, let app = calendarAppFile(name: appName) {
                if !DateIconKeeper.iconIsCurrent() { _ = try? DateIcon.updateCalendarAppIcon() }   // it opens showing today's date
                let o = Process()
                o.executableURL = URL(fileURLWithPath: "/usr/bin/open")
                o.arguments = [app.path]
                try? o.run(); o.waitUntilExit()
                if start.pageAfterStart, let url = url {
                    // The page goes to the app that is now starting: wait for its window, then open it as a new tab.
                    for _ in 0..<80 {
                        if let p = runningPID(siteID: site.id), calendarWindowState(pid: p) == .visible { break }
                        Thread.sleep(forTimeInterval: 0.25)
                    }
                    Thread.sleep(forTimeInterval: 1)
                    let proc = Process()
                    proc.executableURL = URL(fileURLWithPath: bin)
                    proc.arguments = calendarLaunchArguments(siteID: site.id, url: url)
                    proc.standardOutput = FileHandle.nullDevice; proc.standardError = FileHandle.nullDevice
                    try? proc.run()
                }
                return
            }
            if !cold, let p = runningPID(siteID: site.id), runningIsEngine(executable: executablePath(pid: p), engineExecutable: Engine.executable), let s = calendarSite() {
                _ = Engine.spawn(site: s, url: url)   // the running window is the engine: it hands the page to the running instance
                return
            }
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: bin)
            // --direct-launch talks to the running instance itself; plain `site launch` goes through LaunchServices and times out.
            proc.arguments = calendarLaunchArguments(siteID: site.id, url: url)
            proc.standardOutput = FileHandle.nullDevice; proc.standardError = FileHandle.nullDevice
            try? proc.run()
        }
        func stop(_ p: pid_t) {
            // Only reached when the app has no window-sized window at all, so nothing visible is lost.
            kill(p, SIGTERM)
            for _ in 0..<40 where runningPID(siteID: site.id) != nil { Thread.sleep(forTimeInterval: 0.1) }
        }
        var afterwards: (() -> Void)? = nil   // runs once the gate is released
        gatedOpen(url: url?.absoluteString, appUp: windowUp) {
            var pid = runningPID(siteID: site.id)
            if let p = pid {
                // the start page asked of a window that is already up (Sign In while the window shows Google's sign-in): bring it forward,
                // no second tab of the same page
                let state = calendarWindowState(pid: p)
                let plan = calendarAppPlan(state, hasURL: url != nil && !(state == .visible && calendarURLIsStartPage(url)))
                var started = false
                if plan.stopFirst { stop(p); pid = nil }
                if pid != nil, !plan.launchAlways { DispatchQueue.main.async { activate(p) }; return false }
                launch(cold: pid == nil)
                if pid != nil {
                    DispatchQueue.main.async { activate(p) }
                    if plan.recheckAfter {
                        // The attempt may have opened a window; if there is still nothing at all, restart the app as before.
                        Thread.sleep(forTimeInterval: 2)
                        if let q = runningPID(siteID: site.id), calendarWindowState(pid: q) == .none { stop(q); launch(cold: true); started = true; afterwards = { waitAndActivate() } }
                        else if let q = runningPID(siteID: site.id) { DispatchQueue.main.async { activate(q) } }
                    } else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { activate(p) } }
                } else { started = true; afterwards = { waitAndActivate() } }
                return started
            }
            // Nothing runs: start it, whatever a leftover lock file in the profile says.
            guard calendarMayStartCold(processRuns: false, lockFileExists: true) else { return false }
            launch(cold: true)
            afterwards = { waitAndActivate() }
            return true
        }
        // A cold start leaves the window behind the app that was in front: bring it forward once it is on screen (calendarStartPlan).
        func waitAndActivate() {
            guard calendarStartPlan(hasURL: url != nil).activateWhenUp else { return }
            let deadline = Date().addingTimeInterval(CalendarApp.windowDeadline)
            while Date() < deadline {
                if let p = runningPID(siteID: site.id), calendarWindowState(pid: p) == .visible {
                    CalendarApp.setOpenFailed(false)
                    DispatchQueue.main.async { activate(p) }; return
                }
                Thread.sleep(forTimeInterval: 0.3)
            }
            CalendarApp.setOpenFailed(true)
            try? FileManager.default.createDirectory(at: Config.dir, withIntermediateDirectories: true)
            appendOpenLog("\(ISO8601DateFormatter().string(from: Date())) the Calendar window was not on screen \(Int(CalendarApp.windowDeadline)) seconds after the start",
                          to: Config.dir.appendingPathComponent("calendar-open.log"))
            if let p = runningPID(siteID: site.id) { DispatchQueue.main.async { activate(p) } }
        }
        afterwards?()
        DispatchQueue.main.async { completion?() }
    }
}

/// Where a link from an event goes.
enum LinkRoute: String { case calendarApp, browser, refuse }
let longestLink = 4096

/// Pure. Only http and https pages with a host are ever opened (never javascript:, file:, data:, custom schemes, empty or huge text).
/// Google pages (Docs, Drive, Meet, ...) open in the Calendar app, which is already signed in; other sites use the default browser.
func linkRoute(_ url: URL) -> LinkRoute {
    guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
          let host = url.host?.lowercased(), !host.isEmpty, url.absoluteString.count <= longestLink else { return .refuse }
    return isGoogleHost(host) ? .calendarApp : .browser
}

func openLinkURL(_ url: URL) {
    switch linkRoute(url) {
    case .calendarApp: openInCalendarApp(url)
    case .browser: openExternal(url)
    case .refuse: if let log = openLogFile() { appendOpenLog("refused " + String(url.absoluteString.prefix(80)), to: log) }
    }
}

/// The Join button: the same routing as every link, so Google Meet opens in the Calendar app (same sign-in) and Zoom, Teams,
/// Webex and the others open in the default browser, which hands the call to the right app.
func openJoinURL(_ url: URL) { openLinkURL(url) }

/// Every page that opens in the user's default browser goes through here. Tests set NEXTCAL_OPEN_LOG=<file> to have the
/// URL appended to that file instead of opening anything.
func openExternal(_ url: URL) {
    if let log = openLogFile() { appendOpenLog(url.absoluteString, to: log); return }
    guard gateAllowsExternal(url.absoluteString) else { return }   // the same page twice within 2 seconds opens once
    NSWorkspace.shared.open(url)
}

func openLogFile() -> URL? { Config.envPath("NEXTCAL_OPEN_LOG") }

func appendOpenLog(_ line: String, to file: URL) {
    let data = Data((line + "\n").utf8)
    if let h = try? FileHandle(forWritingTo: file) { h.seekToEndOfFile(); h.write(data); try? h.close() }
    else { try? data.write(to: file) }
}

final class EventLinks: NSObject {
    let join: URL?; let page: URL?
    init(join: URL?, page: URL?) { self.join = join; self.page = page }
}

