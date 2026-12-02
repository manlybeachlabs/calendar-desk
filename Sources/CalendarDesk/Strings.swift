import Foundation

// MARK: - Every word of the Welcome window and the Settings & About page, in one place
// The windows must stay short, so the text is a budget: `--first-run-text` and `--settings-text` print every visible string
// with its word count, and the tests fail when a count goes over its limit. Counted words: everything visible except the
// window title, the tagline, button labels and the quiet "Made by Manly Beach Labs" line.

enum WelcomeStage: String, CaseIterable {
    case install, installFailed, lowSpace, waiting, flash, signIn, preparing, watching, stillWaiting, done
}

/// What the Welcome window shows in one stage. No sizes (GB, MB) and no numbers anywhere in it.
struct WelcomeLook {
    var line: String? = nil          // the warm line under the title
    var tiles: [Requirement] = []    // one picture tile per missing item (at most 4): the disclosure of what gets installed
    var reassure: String? = nil      // under the tiles
    var footer: String? = nil        // time and password, under the tiles
    var button: String? = nil
    var buttonEnabled = true
    var note: String? = nil          // quiet line under the button (or the free-space message when there is no button)
    var busy = false                 // spinner next to the note

    /// Words a user sees: the title, the lines, tile names and captions. Button labels and the brand line do not count.
    var visibleWords: Int {
        let tileText = tiles.map { $0.name + " " + $0.caption }
        return wordCount(([Strings.welcomeTitle] + [line, reassure, footer, note].compactMap { $0 } + tileText).joined(separator: " "))
    }
}

func wordCount(_ s: String) -> Int { s.split(whereSeparator: { $0 == " " || $0 == "\n" }).count }

enum Strings {
    static let welcomeTitle = "Welcome to Calendar Desk!"
    static let signInButton = "Sign in to Google Calendar"
    static let installButton = "Install in Terminal"
    static let checkAgainButton = "Check again"

    static let installLine = "Let's get your meetings into your menu bar."
    /// Apple's Developer Tools are free but not open source as a package, so "open source" is only said when they are not in the list.
    static func reassure(_ missing: [Requirement]) -> String {
        missing.contains(.clt) ? "All free and well known." : "All free, open source and well known."
    }
    static let installFooter = "A few minutes. Terminal may ask for your password."
    static let installFailed = "That did not finish. Press Install in Terminal to try again."
    static let lowSpace = "Please free up some space and try again."
    static let waitingForInstall = "Waiting for the installation…"
    static let installed = "All the tools are installed."
    static let signInLine = "You're set up. One last step: sign in to Google."
    static let preparing = "Getting things ready…"
    static let watching = "Waiting for you to sign in…"
    static let stillWaiting = "Still waiting for your sign-in."
    static let done = "You're all set. Your next meeting is in the menu bar. Enjoy!"
    // errors: one plain line, never a path or a technical word
    static let errorOpen = "Couldn't open Google Calendar. Please try again."
    static let errorInstaller = "Couldn't prepare the installer. Please try again."
    /// First line the Terminal window prints.
    static let terminalWelcome = "Setting up Calendar Desk. This takes a few minutes, you can leave it running."

    static func look(_ stage: WelcomeStage, missing: [Requirement]) -> WelcomeLook {
        switch stage {
        case .install: return WelcomeLook(line: installLine, tiles: missing, reassure: reassure(missing), footer: installFooter, button: installButton)
        case .installFailed: return WelcomeLook(line: installFailed, tiles: missing, button: installButton)   // no chevron, no sizes, no reassure/footer: it stays short
        case .lowSpace: return WelcomeLook(line: installLine, button: checkAgainButton, note: lowSpace)
        case .waiting: return WelcomeLook(button: installButton, buttonEnabled: false, note: waitingForInstall, busy: true)   // nothing else
        case .flash: return WelcomeLook(line: installed)
        case .signIn: return WelcomeLook(line: signInLine, button: signInButton)
        case .preparing: return WelcomeLook(line: signInLine, button: signInButton, buttonEnabled: false, note: preparing, busy: true)
        case .watching: return WelcomeLook(line: signInLine, button: signInButton, note: watching, busy: true)
        case .stillWaiting: return WelcomeLook(line: signInLine, button: signInButton, note: stillWaiting)
        case .done: return WelcomeLook(line: done)
        }
    }

    /// Install stages: at most 45 visible words; the other stages at most 20.
    static func budget(_ stage: WelcomeStage) -> Int { [.install, .installFailed, .lowSpace, .waiting].contains(stage) ? 45 : 20 }
}

/// Pure. Whether the script is known to have started: it was seen, it runs now, or it left its "started" marker (a short script can
/// start and end between two checks of the window, so the running marker alone would never be seen).
func installerSeen(before: Bool, running: Bool, startedMarker: Bool) -> Bool { before || running || startedMarker }

/// Pure. What the Welcome window shows next while it waits for the Terminal script. nil: keep waiting.
/// The script ended (or Terminal was closed) after it had started and something is still missing: say it did not finish.
func stageAfterWaiting(missing: Bool, scriptSeen: Bool, scriptRunning: Bool, secondsSinceClick: Double, lowSpace: Bool) -> WelcomeStage? {
    if !missing { return .flash }
    if scriptSeen && !scriptRunning { return lowSpace ? .lowSpace : .installFailed }
    if !scriptSeen && secondsSinceClick > 30 { return lowSpace ? .lowSpace : .install }   // Terminal never started the script: just the button again
    return nil
}

// MARK: Settings & About

/// The one page "Settings & About". Counted: every visible string except button labels and toggle labels.
enum SettingsText {
    static let name = "Calendar Desk"
    static func versionLine(_ version: String) -> String { "\(version) · Free and open source (\(Brand.license))" }
    static let settingsHeading = "Settings"
    static let openAtLoginToggle = "Open at login"              // toggle label (not counted)
    static let liveToggle = "Live updates (unofficial)"         // toggle label (not counted)
    static let liveHelp = "Asks Google's web service with your sign-in. May stop working."
    static let addressButton = "Use a private calendar address…"
    static let setupButton = "Set up Google Calendar…"
    static let madeHeading = "Made by \(Brand.name)"
    static let moreTools = "More free tools for builders."
    static let buttons = ["Website", "Follow on X", "GitHub", "AI Limiter"]
    static let notAffiliated = "Not affiliated with Google."
    static let uninstallButton = "Uninstall Calendar Desk…"
    // one-line results under the buttons
    static let addressChecking = "Checking the address…"
    static func addressConnected(_ n: Int) -> String { "Connected: \(eventCountText(n)) in the next 3 days." }
    static let addressEmpty = "Copy your calendar's secret address first, then try again."
    static let addressFailed = "Couldn't read that address. Please try again."
    static let budget = 70

    /// Resting state of the page (what a user sees on opening it).
    static func visibleStrings(version: String) -> [String] {
        [name, versionLine(version), settingsHeading, liveHelp, madeHeading, moreTools, notAffiliated]
    }
    /// Everything the page can say in its result line.
    static func resultStrings() -> [String] { [addressChecking, addressConnected(9), addressEmpty, addressFailed] }
}

// MARK: Status line of the menu: one plain sentence, never a raw error, never a path
// The technical detail goes to manly-calendar.log in the settings folder (`logDetail`).

enum Plain {
    // Each sentence fits the 400 pt menu without being cut: at most 44 characters (checked by `--status-lines` in the tests).
    static let pausedWithAddress = "Live updates paused. Using private address."
    static func pausedUntil(_ time: String) -> String { "Live updates paused until \(time)." }
    static let pausedPrefix = "Live updates paused"
    static let liveFailedWithAddress = "Live updates down. Using private address."
    static let downPrefix = "Live updates down"
    static let signedOut = "Signed out of Google."
    static let googleRefused = "Google refused. Try signing in again."
    static let googleOffline = "Can't reach Google right now."
    static let slowDown = "Google asked Calendar Desk to slow down."
    static let liveOther = "Couldn't read your calendar right now."
    static let addressUnreadable = "Couldn't read your calendar address."
    static let addressOffline = "Can't reach your calendar address."
    static let liveOff = "Live updates are off. Add a private address."
    static let noSource = "No calendar yet. Open Settings & About…"
    static func upToDate(_ time: String) -> String { "Up to date · Updated \(time)" }
    static let maxLength = 44

    /// What the item under a status line offers.
    enum Action { case signIn, privateAddress }
    static let signInItem = "Sign In Again…"
    static let addressItem = "Use a Private Calendar Address…"
    static func action(for line: String) -> Action? {
        if line == signedOut || line == googleRefused { return .signIn }
        if line.hasPrefix(pausedPrefix) || line.hasPrefix(downPrefix) { return .privateAddress }
        return nil
    }

    /// Every sentence (the sample time stands in for the real one).
    static var all: [String] {
        [pausedWithAddress, pausedUntil("12:30 PM"), liveFailedWithAddress, signedOut, googleRefused, googleOffline, slowDown, liveOther,
         addressUnreadable, addressOffline, liveOff, noSource, upToDate("12:30 PM")]
    }

    /// A failure of live mode as one plain sentence.
    static func live(_ error: Error) -> String {
        guard let e = error as? LiveError else { return liveOther }
        switch e.kind {
        case .notSignedIn, .loginUnreadable: return signedOut
        case .offline: return googleOffline
        case .http: return e.status == 401 ? signedOut : (e.status == 403 ? googleRefused : (e.status == 429 ? slowDown : liveOther))
        case .changed: return liveOther
        }
    }

    /// A failure of the private calendar address as one plain sentence.
    static func address(_ error: Error) -> String {
        if let e = error as? LiveError, e.kind == .offline { return addressOffline }
        if (error as NSError).domain == NSURLErrorDomain { return addressOffline }
        return addressUnreadable
    }
}
