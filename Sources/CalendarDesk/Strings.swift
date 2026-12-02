import Foundation

// MARK: - Every word of the Welcome window and the Settings & More page, in one place
// The windows must stay short, so the text is a budget: `--first-run-text` and `--settings-text` print every visible string
// with its word count, and the tests fail when a count goes over its limit. Counted words: everything visible except the
// window title, the tagline, button labels and the quiet "Made by Manly Beach Labs" line.

enum WelcomeStage: String, CaseIterable {
    case install, installFailed, lowSpace, waiting, flash, signIn, preparing, watching, stillWaiting, done
}

/// What the Welcome window shows in one stage. No sizes (GB, MB) and no numbers anywhere in it, except "Step N of 4".
struct WelcomeLook {
    var line: String? = nil          // the warm line under the title
    var tiles: [Requirement] = []    // one small tile per missing item (at most 4), below the button: the disclosure of what gets installed
    var button: String? = nil
    var buttonEnabled = true
    var note: String? = nil          // quiet line under the button (or the free-space message when there is no button)
    var busy = false                 // spinner next to the note
    var smallPrint: String? = nil    // 11 pt, under the tiles (install) or under the button (the sign-in disclosure)

    /// Words a user sees: the title, the lines, tile names and captions. Button labels and the brand line do not count.
    var visibleWords: Int {
        let tileText = tiles.map { $0.name + " " + $0.caption }
        return wordCount(([Strings.welcomeTitle] + [line, note, smallPrint].compactMap { $0 } + tileText).joined(separator: " "))
    }
}

func wordCount(_ s: String) -> Int { s.split(whereSeparator: { $0 == " " || $0 == "\n" }).count }

enum Strings {
    static let welcomeTitle = "Welcome to Calendar Desk!"
    static let signInButton = "Sign In to Google…"
    static let installButton = "Install in Terminal"
    static let showTerminalButton = "Show Terminal"
    static let storageButton = "Open Storage Settings…"
    static let doneButton = "Done"
    static let storageURL = "x-apple.systempreferences:com.apple.settings.Storage"

    static let installLine = "First, a few free tools."
    static let installNote = "Opens Terminal and Apple's installer. Can take a while."
    /// Apple's Developer Tools are free but not open source as a package, so "open source" is only said when they are not in the list.
    static func reassure(_ missing: [Requirement]) -> String {
        "All " + (missing.contains(.clt) ? "" : "open source and ") + "well known. Your password stays hidden as you type."
    }
    static let waitingLine = "Installing in Terminal…"
    static let waitingNoStep = "Follow the steps in Terminal."
    static func waitingStep(_ n: Int, of total: Int, _ name: String) -> String { "Step \(n) of \(total): \(name). Follow the steps in Terminal." }
    static let installOrAddress = "Or use a private calendar address: Settings & More."
    /// One line per reason the script wrote (T1); anything else: the plain default.
    static func failureLine(_ reason: String?) -> String {
        switch reason {
        case "admin": return "This needs a Mac administrator account."
        case "network": return "No internet connection. Connect and try again."
        case "clt-cancelled": return "Apple's installer was closed. Try again and click Install."
        default: return "That did not finish. Try again."
        }
    }
    static let lowSpaceLine = "Your Mac is almost out of space."
    static let lowSpaceNote = "Calendar Desk continues by itself when there's room."
    static let installed = "All the tools are installed."
    static let signInLine = "One last step: sign in to Google."
    static let disclosure = "Unofficial: Calendar Desk reads your calendar with this sign-in. It may stop working."
    static let preparing = "Getting things ready…"
    static let watching = "Waiting for you to sign in…"
    static let stillWaiting = "Window closed? Click Sign In to Google again."
    static let done = "You're all set. Calendar Desk is in your Dock, your next meeting in the menu bar."
    // errors: one plain line, never a path or a technical word
    static let errorOpen = "Couldn't open the Calendar Desk window. Please try again."
    static let errorInstaller = "Couldn't prepare the installer. Please try again."
    /// First line the Terminal window prints.
    static let terminalWelcome = "Setting up Calendar Desk. This takes a while. You can leave it running."

    /// `step`: the line for the waiting note, already worked out from the step marker. `failure`: the reason word of the last run.
    static func look(_ stage: WelcomeStage, missing: [Requirement], step: String? = nil, failure: String? = nil) -> WelcomeLook {
        switch stage {
        case .install: return WelcomeLook(line: installLine, tiles: missing, button: installButton, note: installNote, smallPrint: reassure(missing))
        case .installFailed: return WelcomeLook(line: failureLine(failure), tiles: missing, button: installButton, note: installOrAddress)
        case .lowSpace: return WelcomeLook(line: lowSpaceLine, button: storageButton, note: lowSpaceNote)
        case .waiting: return WelcomeLook(line: waitingLine, tiles: missing, button: showTerminalButton, note: step ?? waitingNoStep, busy: true)
        case .flash: return WelcomeLook(line: installed)
        case .signIn: return WelcomeLook(line: signInLine, button: signInButton, smallPrint: disclosure)
        case .preparing: return WelcomeLook(line: signInLine, button: signInButton, buttonEnabled: false, note: preparing, busy: true, smallPrint: disclosure)
        case .watching: return WelcomeLook(line: signInLine, button: signInButton, note: watching, busy: true, smallPrint: disclosure)
        case .stillWaiting: return WelcomeLook(line: signInLine, button: signInButton, note: stillWaiting, smallPrint: disclosure)
        case .done: return WelcomeLook(line: done, button: doneButton)
        }
    }

    /// Install stages: at most 45 visible words; the sign-in stages 32; the others 20.
    static func budget(_ stage: WelcomeStage) -> Int {
        switch stage {
        case .install, .installFailed, .lowSpace, .waiting: return 45
        case .signIn, .preparing, .watching, .stillWaiting: return 32
        case .flash, .done: return 20
        }
    }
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

// MARK: Settings & More

/// The one page "Settings & More". Counted: every visible string except button labels and toggle labels.
enum SettingsText {
    static let name = "Calendar Desk"
    static func versionLine(_ version: String) -> String { "\(version) · Free and open source (\(Brand.license))" }
    static let settingsHeading = "Settings"
    static let openAtLoginToggle = "Open at login"              // toggle label (not counted)
    static let liveToggle = "Live updates (unofficial)"         // toggle label (not counted)
    static let liveHelp = "Asks Google's web service with your sign-in. May stop working."
    static let addressButton = "Paste Private Calendar Address"
    static let setupButton = "Set Up Calendar Desk…"
    static let madeHeading = "Made by \(Brand.name)"
    static let moreTools = "More free apps from Manly Beach Labs."
    static let buttons = ["Website", "Follow on X", "GitHub", "AI Limiter"]
    static let whatsNew = "What's new"
    static let notAffiliated = "Not affiliated with Google."
    static let uninstallButton = "Uninstall Calendar Desk…"
    // one-line results under the buttons
    static let addressChecking = "Checking the address…"
    static func addressConnected(_ n: Int) -> String { "Connected: \(eventCountText(n)) in the next 3 days." }
    static let addressEmpty = "Copy your private calendar address first (in Google Calendar: Settings > your calendar > Secret address in iCal format), then press Paste again."
    static let addressFailed = "Couldn't read that address. Please try again."
    static let budget = 70

    /// Resting state of the page (what a user sees on opening it).
    static func visibleStrings(version: String) -> [String] {
        [name, versionLine(version), whatsNew, settingsHeading, liveHelp, madeHeading, moreTools, notAffiliated]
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
    static let noSource = "No calendar yet. Open Settings & More…"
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
