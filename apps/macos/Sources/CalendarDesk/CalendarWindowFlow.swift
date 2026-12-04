import Cocoa

// MARK: - Calendar Desk is the Calendar app
// To the person there is one app: Calendar Desk, with its Dock icon, its window, its menus and a menu bar item. Two programs make
// it: the Calendar app (the web app in its own window, with the Dock icon) and Calendar Desk's own program (the menu bar item, the
// settings, the date icon). This file decides how they hand over to each other. Pure decisions first, so they can be tested.

/// The Calendar app is called like the product: its Dock label, its menu, Cmd-Tab and its notifications all show the name.
enum CalendarAppName {
    static let wanted = "Calendar Desk"

    /// The new name for the Calendar app, or nil when nothing is to be done: it already has that name, or it is running now
    /// (renaming moves its app file, so it waits until the app is closed).
    /// `nameTaken`: another app already has this name in the Applications folder where the Calendar app lives (Calendar Desk's own
    /// program, copied there by hand): firefoxpwa would write over it, so nothing is done.
    static func renameTo(current: String, running: Bool, nameTaken: Bool = false) -> String? { current == wanted || running || nameTaken ? nil : wanted }

    /// True when `<Applications>/<wanted>.app` exists and is not a firefoxpwa web app.
    static func nameIsTakenByAnotherApp() -> Bool {
        let plist = Config.appsDir.appendingPathComponent("\(wanted).app/Contents/Info.plist")
        guard let d = NSDictionary(contentsOf: plist), let id = d["CFBundleIdentifier"] as? String else { return false }
        return !id.hasPrefix("si.filips.firefoxpwa.site.")
    }

    /// Renames the Calendar app once (`firefoxpwa site update --name`), then puts today's date on its new icon. Blocking.
    @discardableResult
    static func ensure() -> Bool {
        guard let site = calendarSite(), let bin = firefoxPWAPath(),
              let name = renameTo(current: site.name, running: runningPID(siteID: site.id) != nil, nameTaken: nameIsTakenByAnotherApp()) else { return false }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: bin)
        p.arguments = ["site", "update", site.id, "--name", name]
        NativeArch.prefer(p)
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return false }
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { return false }
        _ = try? DateIcon.updateCalendarAppIcon()
        Engine.applyStarterAsync()   // a rename moves the app file: its starter is written again
        return true
    }
}

/// Why Calendar Desk was started.
enum LaunchReason: String, CaseIterable {
    case user          // opened from Applications, Spotlight, Launchpad or the Dock
    case loginItem     // started by macOS when the person logged in
    case showSettings  // "Settings & More…" in the Calendar app: only the settings
    case checkForUpdates  // "Check for Updates…" in the Calendar app's menu: only the update check
    case background    // the Calendar app started it so the menu bar item is there: nothing to show
}

func launchReason(arguments: [String], launchedAsLoginItem: Bool) -> LaunchReason {
    if arguments.contains("--show-settings") { return .showSettings }
    if arguments.contains("--check-for-updates") { return .checkForUpdates }
    if arguments.contains("--background") { return .background }
    return launchedAsLoginItem ? .loginItem : .user
}

/// Opening Calendar Desk opens the app: the Calendar window comes to the front. Not at login (the person did not ask for it),
/// not for the settings, not when the Calendar app is not set up yet (the Welcome window leads there).
func launchOpensCalendarWindow(_ reason: LaunchReason, calendarAppSetUp: Bool) -> Bool { reason == .user && calendarAppSetUp }

/// What a second opening of a running Calendar Desk does (the Applications folder, Spotlight, Launchpad).
enum ReopenAction: String { case welcome, calendarWindow, settings }
func reopenAction(installRequested: Bool, connected: Bool, hasVisibleWindows: Bool, calendarAppSetUp: Bool) -> ReopenAction {
    if installRequested, !hasVisibleWindows, !connected { return .welcome }
    return calendarAppSetUp ? .calendarWindow : .settings
}

func calendarAppIsSetUp() -> Bool { calendarSite() != nil && firefoxPWAPath() != nil }

func launchedAsLoginItem() -> Bool {
    guard let e = NSAppleEventManager.shared().currentAppleEvent else { return false }
    return e.eventID == AEEventID(kAEOpenApplication)
        && e.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
}

enum CalendarWindowFlowTables {
    /// `CalendarDesk --launch-table`: what each way of starting or opening Calendar Desk does.
    static func launchTable() -> [String] {
        var out = ["# starting Calendar Desk: does the Calendar window open?"]
        for r in LaunchReason.allCases {
            for setUp in [true, false] {
                out.append("\(r.rawValue), Calendar app \(setUp ? "set up" : "not set up"): " + (launchOpensCalendarWindow(r, calendarAppSetUp: setUp) ? "open the Calendar window" : "do not open it"))
            }
        }
        out.append("# starting Calendar Desk: does the Calendar window app start too (hidden, not in front)?")
        for r in LaunchReason.allCases {
            for setUp in [true, false] {
                out.append("\(r.rawValue), Calendar app \(setUp ? "set up" : "not set up"): " + (loginStartsWindowApp(r, calendarAppSetUp: setUp) ? "start it hidden, not activated" : "do not start it"))
            }
        }
        out.append("# the reason, from the arguments")
        for (args, login) in [([String](), false), ([], true), (["--show-settings"], false), (["--check-for-updates"], false), (["--background"], false), (["--show-settings", "--background"], true)] {
            out.append("arguments \(args.isEmpty ? "(none)" : args.joined(separator: " ")), login item \(login ? "yes" : "no"): \(launchReason(arguments: args, launchedAsLoginItem: login).rawValue)")
        }
        out.append("# opening Calendar Desk again while it runs")
        for install in [true, false] { for connected in [true, false] { for windows in [true, false] { for setUp in [true, false] {
            out.append("install requested \(install ? "yes" : "no"), connected \(connected ? "yes" : "no"), window showing \(windows ? "yes" : "no"), Calendar app \(setUp ? "set up" : "not set up"): \(reopenAction(installRequested: install, connected: connected, hasVisibleWindows: windows, calendarAppSetUp: setUp).rawValue)")
        } } } }
        return out
    }

    /// `CalendarDesk --rename-table`: when the Calendar app is renamed to the product's name.
    static func renameTable() -> [String] {
        var out = ["# the Calendar app's name (wanted: \(CalendarAppName.wanted))"]
        for name in ["Google Calendar", "Calendar", CalendarAppName.wanted] {
            for running in [false, true] {
                for taken in [false, true] {
                    out.append("named \"\(name)\", \(running ? "running" : "not running"), \(taken ? "another app has the new name in the Applications folder" : "name free"): " + (CalendarAppName.renameTo(current: name, running: running, nameTaken: taken).map { "rename to \"\($0)\"" } ?? "leave as it is"))
                }
            }
        }
        return out
    }
}
