import Foundation

// MARK: - Every word of the Welcome window and the Settings & More page, in one place
// The windows must stay short, so the text is a budget: `--first-run-text` and `--settings-text` print every visible string
// with its word count, and the tests fail when a count goes over its limit. Counted words: everything visible except the
// window title, the tagline, button labels and the quiet "Made by Manly Beach Labs" line.

enum WelcomeStage: String, CaseIterable {
    case moveFirst, install, installFailed, lowSpace, installing, waiting, flash, signIn, preparing, watching, stillWaiting, done
}

/// What the Welcome window shows in one stage. No sizes (GB, MB) and no numbers anywhere in it, except "Step N of 4".
struct WelcomeLook {
    var title: String? = nil         // replaces the welcome title (the installing stage)
    var line: String? = nil          // the warm line under the title
    var tiles: [Requirement] = []    // one small tile per missing item (at most 4), below the button: the disclosure of what gets installed
    var button: String? = nil
    var buttonEnabled = true
    var note: String? = nil          // quiet line under the button (or the free-space message when there is no button)
    var busy = false                 // spinner next to the note
    var tileCaptions = true          // false: the tiles show only their names (after a failure; the captions were seen on the first screen)
    var why: String? = nil           // the password explanation: its own line under the note, in every install stage while a password-needing item is missing
    var smallPrint: String? = nil    // 11 pt, under the tiles (install) or under the button (the sign-in disclosure)

    /// Words a user sees: the title, the lines, tile names and captions. Button labels and the brand line do not count.
    var visibleWords: Int {
        let tileText = tiles.map { tileCaptions ? $0.name + " " + $0.caption : $0.name }
        return wordCount(([title ?? Strings.welcomeTitle] + [line, note, why, smallPrint].compactMap { $0 } + tileText).joined(separator: " "))
    }
}

func wordCount(_ s: String) -> Int { s.split(whereSeparator: { $0 == " " || $0 == "\n" }).count }

enum Strings {
    static let welcomeTitle = "Welcome to Calendar Desk!"
    static let signInButton = "Sign In to Google…"
    static let installButton = "Install"
    static let showTerminalButton = "Show Terminal"
    static let showAppleButton = "Show Apple's Installer"
    static let storageButton = "Open Storage Settings…"
    static let doneButton = "Done"
    static let storageURL = "x-apple.systempreferences:com.apple.settings.Storage"

    static let installLine = "First, a few free tools."
    /// The usual install (Calendar Desk carries firefoxpwa): Mozilla's Firefox is the one thing to download.
    static let engineOnlyLine = "First, one free download: Firefox, from Mozilla."
    static let engineOnlyNote = "Takes a minute or two."
    static func onlyEngine(_ missing: [Requirement]) -> Bool { missing == [.runtime] }
    static func installLine(_ missing: [Requirement]) -> String { onlyEngine(missing) ? engineOnlyLine : installLine }
    /// Apple's tools and Homebrew install into the Mac's system folders: only they need the Mac password.
    static func needsPassword(_ missing: [Requirement]) -> Bool { missing.contains(.clt) || missing.contains(.brew) }
    static let installNote = "Can take a while."
    /// Said before Install is pressed, in every install stage (first time, after a cancel, after a failure) while something that needs
    /// the Mac password is missing; nil when nothing does. Not tied to the status line, which says what happened last.
    static func passwordWhy(_ missing: [Requirement], intel: Bool = Strings.intelMac) -> String? {
        guard needsPassword(missing) else { return nil }
        // An Intel Mac with Homebrew missing: Homebrew's package is for Apple silicon only, so its install script asks with sudo, and the
        // password is typed into the box of this window (written to the script, never kept). Saying "never sees it" would be untrue there.
        if intel && missing.contains(.brew) { return "Homebrew needs your Mac password, typed in the box here. It goes to macOS, never kept." }
        return "macOS asks for your Mac password to install into system folders. Calendar Desk never sees it."
    }
    /// The install script's own test (`uname -m` is not arm64: no Homebrew package route). NEXTCAL_FAKE_ARCH=x86_64|arm64 fakes it (tests).
    static var intelMac: Bool {
        if let f = ProcessInfo.processInfo.environment["NEXTCAL_FAKE_ARCH"] { return f != "arm64" }
        var u = utsname(); uname(&u)
        let machine = withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return machine != "arm64"
    }
    // The installing stage: the setup runs inside the window.
    static let installingTitle = "Setting up Calendar Desk"
    static let hideDetails = "Hide details"
    static let showDetails = "Show details"
    static let openInTerminal = "Open in Terminal instead"
    static let cancelButton = "Cancel"
    static let stopQuestion = "Stop the setup?"
    static let stopInfo = "Finished steps are kept. Press Install to start again."
    static let stopButton = "Stop"
    static let keepButton = "Keep Going"
    static let passwordHint = "Your Mac asks for its password in the box below. Type it there and press Return. Nothing shows while you type."
    static let adminHint = "macOS asks for your password in its own window. Calendar Desk never sees it."

    static let appleOwnWindowLine = "Apple's own installer is open. Click Install there."
    /// Apple's Developer Tools are free but not open source as a package, so "open source" is only said when they are not in the list.
    static func reassure(_ missing: [Requirement]) -> String {
        // the Mac password is asked only for Apple's tools and Homebrew
        if onlyEngine(missing) { return "Free and open source, straight from Mozilla." }
        return "All " + (missing.contains(.clt) ? "" : "open source and ") + "well known."
    }
    static let waitingLine = "Installing in Terminal…"
    static let waitingNoStep = "Follow the steps in Terminal."
    static func waitingStep(_ n: Int, of total: Int, _ name: String) -> String { "Step \(n) of \(total): \(name). Follow the steps in Terminal." }
    /// Apple's step: the thing to do is in Apple's own window, not in Terminal.
    static func waitingStepApple(_ n: Int, of total: Int, _ name: String) -> String { "Step \(n) of \(total): \(name). Click Install in Apple's window." }
    /// The app runs from the disk image (or a translocated path): nothing is installed until it sits in Applications.
    static let moveFirstLine = "Drag Calendar Desk to Applications first, then open it from there."
    /// One line per reason the script wrote (T1); anything else: the plain default.
    static func failureLine(_ reason: String?) -> String {
        switch reason {
        case "admin": return "This needs a Mac administrator account."
        case "network": return "No internet connection. Connect and try again."
        case "clt-cancelled": return "Apple's installer was closed. Try again and click Install."
        case "clt-timeout": return "Apple's installer stopped. Try again."
        case "brew": return "Homebrew did not install."
        case "pwa": return "Firefox PWA did not install."
        case "runtime": return "The Firefox engine did not download. Try again."
        case "mozilla": return "Mozilla's download site did not answer. Try again later."
        case "disk": return "Your Mac is out of space. Free some space and try again."
        case "stopped": return "The setup was stopped. Press Install to start again."
        case "admin-cancelled": return "macOS's password window was cancelled. Press Install to try again."
        default: return "That did not finish. Try again."
        }
    }
    /// The reasons the script can write, for the golden.
    static let failureReasons = ["admin", "admin-cancelled", "network", "clt-cancelled", "clt-timeout", "brew", "pwa", "runtime", "mozilla", "disk", "stopped"]
    static let failureNote = "The setup log in the settings folder shows what went wrong."
    /// Only these reasons have something to read in Terminal (the others already say what to do).
    static func failureHasNote(_ reason: String?) -> Bool { ["brew", "pwa", "runtime", "clt-timeout"].contains(reason ?? "") || !failureReasons.contains(reason ?? "") }
    static let lowSpaceLine = "Your Mac is almost out of space."
    static let lowSpaceNote = "Calendar Desk continues by itself when there's room."
    static let installed = "All the tools are installed."
    static let signInLine = "One last step: sign in to Google."
    /// Someone who finished the set-up before (Sign In Again…, or tools removed since) is not a newcomer.
    static let signInAgainLine = "Sign in to Google again."
    /// While Sign In waits for the Calendar window to be made (usually done in the background during the Install step).
    static let preparing = "Preparing the Calendar window…"
    /// The same, with the part that runs now (the background work has three: web app, first start, icon).
    /// In words (the Welcome window shows no digits): "Preparing the Calendar window… step two of three".
    static func preparingStep(_ n: Int, of total: Int) -> String { "Preparing the Calendar window… step \(spelled(n)) of \(spelled(total))" }
    private static func spelled(_ n: Int) -> String { ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"][min(max(n, 0), 9)] }
    /// The background work stopped with an error: Sign In does it again now, and says so.
    static let preparingAgain = "That didn't finish earlier. Preparing the Calendar window again…"
    static let watching = "Waiting for you to sign in…"
    static let stillWaiting = "Window closed? Click Sign In to Google again."
    static let done = "You're all set. Calendar Desk is in your Dock, your next meeting in the menu bar."
    // errors: one plain line, never a path or a technical word
    static let errorOpen = "Couldn't open the Calendar Desk window."
    /// The step of the Calendar window's setup that failed (docs/spec-report-problem.md): the Welcome window says which.
    static let setupErrorProfile = "Couldn't set up the Calendar Desk window's profile."
    static let setupErrorSite = "Couldn't install the Calendar Desk window."
    static let setupErrorSettings = "Couldn't save the Calendar Desk window's settings."
    static let setupErrorFirstStart = "The Calendar Desk window couldn't start for the first time."
    static let setupErrorEngine = "Couldn't download the browser engine for the Calendar Desk window. Check your internet connection."
    /// The error line for a failed run of the background work (a step's own line, else the plain one).
    static func setupError(_ f: SetupStepFailure?) -> String { f?.step.errorLine ?? errorOpen }
    static let tryAgainButton = "Try Again"
    static let reportLink = "Report a Problem…"
    // the report form (ReportWindow.swift, docs/spec-report-form.md)
    static let reportTitle = "Report a Problem"
    static let feedbackTitle = "Send Feedback"
    static let reportNotice = "Nothing is sent until you press Send. Private details are removed from every file below."
    static let reportNoticed = "What we noticed"
    static let reportNothingUnusual = "Nothing unusual found."
    static let reportWhatHappened = "What happened?"
    static let feedbackMessage = "Your message"
    static let reportEmailLabel = "Your email (optional)"
    static let reportEmailNote = "Only used to answer this report."
    static let reportFiles = "Files we'll send"
    static let reportView = "View"
    static let reportSend = "Send Report"
    static let feedbackSend = "Send"
    static let reportTryAgain = "Try Again"
    static let reportOpenIssue = "Open GitHub Issue…"
    static let reportCopy = "Copy"
    static let reportCopied = "Copied"
    static let reportSending = "Sending…"
    static let reportBadEmail = "That email address doesn't look right."
    static let reportTooManyLinks = "Please keep to 3 links or fewer in your note."
    static func reportSent(_ id: String) -> String { "Sent. Report number \(id)" }
    static let reportFailed = "Couldn't send the report. Check your internet connection and try again."
    static func reportRefused(_ error: String, github: Bool) -> String { "Couldn't send the report: \(error)" + (github ? " You can open a GitHub issue instead." : "") }
    static let feedbackChooserTitle = "Send Feedback"
    static let feedbackChooserText = "How would you like to send it?"
    static let feedbackGitHub = "Open a GitHub issue (recommended)"
    static let feedbackMessageButton = "Send a message"
    static let feedbackCancel = "Cancel"
    static let crashPromptTitle = "Calendar Desk quit unexpectedly last time. Send a report?"
    static let crashNotNow = "Not Now"
    static let crashReview = "Review Report…"
    static let sendFeedbackMenu = "Send Feedback…"
    static let errorInstaller = "Couldn't prepare the installer. Please try again."
    /// First line the Terminal window prints.
    static let terminalWelcome = "Setting up Calendar Desk. This takes a while. You can leave it running."
    /// The same first line when only Mozilla's Firefox is downloaded (the usual install): the Welcome window says "a minute or two".
    static let terminalWelcomeEngineOnly = "Setting up Calendar Desk. This takes a minute or two."

    /// `step`: the line for the waiting note, already worked out from the step marker. `failure`: the reason word of the last run.
    /// `prepNote`: the note of the preparing stage (which part runs, or that the window is opening); the plain one when nil.
    static func look(_ stage: WelcomeStage, missing: [Requirement], step: String? = nil, appleStep: Bool = false, failure: String? = nil, returning: Bool = false, prepNote: String? = nil) -> WelcomeLook {
        let signLine = returning ? signInAgainLine : signInLine
        switch stage {
        case .moveFirst: return WelcomeLook(line: moveFirstLine)
        case .install: return WelcomeLook(line: installLine(missing), tiles: onlyEngine(missing) ? [] : missing, button: installButton, note: needsPassword(missing) || onlyEngine(missing) ? nil : installNote, why: passwordWhy(missing), smallPrint: onlyEngine(missing) ? nil : reassure(missing))
        case .installFailed: return WelcomeLook(line: failureLine(failure), tiles: onlyEngine(missing) ? [] : missing, button: installButton, note: failureHasNote(failure) ? failureNote : nil, tileCaptions: false, why: passwordWhy(missing))   // names only on a second look: the explanation takes the captions' words, so the stage stays within 45
        case .lowSpace: return WelcomeLook(line: lowSpaceLine, button: storageButton, note: lowSpaceNote)
        case .installing: return WelcomeLook(title: installingTitle, tiles: [], button: nil)
        case .waiting: return WelcomeLook(line: waitingLine, tiles: onlyEngine(missing) ? [] : missing, button: appleStep ? showAppleButton : showTerminalButton, note: step ?? waitingNoStep, busy: true)
        case .flash: return WelcomeLook(line: installed)
        case .signIn: return WelcomeLook(line: signLine, button: signInButton)
        case .preparing: return WelcomeLook(line: signLine, button: signInButton, buttonEnabled: false, note: prepNote ?? preparing, busy: true)
        case .watching: return WelcomeLook(line: signLine, button: signInButton, note: watching, busy: true)
        case .stillWaiting: return WelcomeLook(line: signLine, button: signInButton, note: stillWaiting)
        case .done: return WelcomeLook(line: done, button: doneButton)
        }
    }

    /// Install stages: at most 45 visible words; the sign-in stages 32; the others 20.
    static func budget(_ stage: WelcomeStage) -> Int {
        switch stage {
        case .install, .installFailed, .lowSpace, .waiting, .installing: return 45
        case .moveFirst: return 20
        case .signIn, .preparing, .watching, .stillWaiting: return 32
        case .flash, .done: return 20
        }
    }
}

/// Pure. The stage the Welcome window opens at. `forceSignIn` (menu "Sign In Again…"): a cookie that is still on disk does not
/// count as signed in, so the person always gets "Sign In to Google…" (unless something is missing or the app must be moved first).
func welcomeStartStage(forceSignIn: Bool, connected: Bool, privateAddress: Bool, missing: Bool, scriptRunning: Bool, lowSpace: Bool, fromDiskImage: Bool) -> WelcomeStage {
    if !forceSignIn, connected || privateAddress { return .done }
    if fromDiskImage { return .moveFirst }
    if missing { return scriptRunning ? .waiting : (lowSpace ? .lowSpace : .install) }
    return .signIn
}

/// Pure. Whether the sign-in has happened. After "Sign In Again…" the cookie that was on disk before (`stale`) does not count:
/// only a different one does.
/// A live read that worked after the window opened counts too (Google may keep the same cookie after a refusal or a re-confirmation).
func welcomeConnected(cookiePresent: Bool, fingerprint: String?, stale: String?, liveReadOK: Bool = false) -> Bool {
    cookiePresent && (stale == nil || fingerprint != stale || liveReadOK)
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
    static let liveToggle = "Live updates"         // toggle label (not counted)
    static let liveHelp = "Your next meetings in the menu bar. Off: no meetings in the menu."
    static let setupButton = "Set Up Calendar Desk…"
    static let madeHeading = "Made by \(Brand.name)"
    static let moreTools = "More free apps for your Mac."
    static let buttons = ["Website", "Follow on X", "GitHub"]
    static let whatsNew = "What's new"
    static let budget = 70

    /// Resting state of the page (what a user sees on opening it).
    static func visibleStrings(version: String) -> [String] {
        [name, versionLine(version), whatsNew, settingsHeading, liveHelp, madeHeading, moreTools]
    }
    /// Everything the page can say in its result line.
    static func resultStrings() -> [String] { [] }   // the page has no result line of its own any more (only Open at login problems)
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
    static let addressUnreadable = "Couldn't read your private address."
    static let addressOffline = "Can't reach your private address."
    static let liveOff = "Live updates are off."
    static let noSource = "No calendar yet."
    static func upToDate(_ time: String) -> String { "Up to date · Updated \(time)" }
    /// No network, and the last list is still shown: the status row says so (the time is when that list was read).
    static func offlineUpdated(_ time: String) -> String { "Offline · updated \(time)" }
    static func offlineUpdatedOn(_ day: String, _ time: String) -> String { "Offline · updated \(day) \(time)" }
    static let maxLength = 44

    /// What the item under a status line offers.
    enum Action { case signIn, turnOnLive, setUp }
    static let signInItem = "Sign In Again…"
    static let turnOnLiveItem = "Turn On Live Updates"
    static let setUpItem = "Set Up Calendar Desk…"
    static func action(for line: String) -> Action? {
        if line == signedOut || line == googleRefused { return .signIn }
        if line == liveOff { return .turnOnLive }
        if line == noSource { return .setUp }
        return nil
    }

    /// Every sentence (the sample time stands in for the real one).
    static var all: [String] {
        [pausedWithAddress, pausedUntil("12:30 PM"), liveFailedWithAddress, signedOut, googleRefused, googleOffline, slowDown, liveOther,
         addressUnreadable, addressOffline, liveOff, noSource, upToDate("12:30 PM"), offlineUpdated("12:30 PM"), offlineUpdatedOn("Tue", "12:30 PM")]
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

/// Words of the updates part (Updates.swift) of Settings & More and of the menu (the toggle and the button are not counted in the page's budget,
/// like the page's other toggles and buttons).
enum UpdateText {
    static let menuItem = "Check for Updates…"
    static let toggle = "Check for updates automatically"
    static let button = "Check for Updates…"
    static let cannotUpdate = "This copy cannot update itself: download the newest version from GitHub."
}

// MARK: - Passkeys (Touch ID sign-in in the Calendar window)

/// The words of the one question that turns passkeys on (a restart of the Calendar window), and of the menu row that asks it again.
/// Written for someone who has never heard of Firefox, engines or passkeys: what they get, what happens, one action (owner, 4 Dec:
/// "write the text for a normal person"). Two versions were offered side by side; `.benefit` is the default. NEXTCAL_PASSKEY_WORDS=b
/// shows the other (evidence pictures, or the owner's switch until the choice is final).
struct PasskeyQuestion: Equatable {
    let title: String, body: String, restart: String, notNow: String, menuRow: String
    /// A: the title says what they get.
    static let benefit = PasskeyQuestion(
        title: "Turn on Touch ID sign-in?",
        body: "Sign in to Google with Touch ID or your phone instead of typing your password. "
            + "The Calendar window closes and opens again in a few seconds. Nothing is lost.",
        restart: "Restart Now", notNow: "Not Now", menuRow: "Turn On Touch ID Sign-In…")
    /// B: the title says what happens.
    static let restartFirst = PasskeyQuestion(
        title: "Restart the Calendar window?",
        body: "After a quick restart you can sign in to Google with Touch ID or your phone. "
            + "It takes a few seconds. Your tabs and sign-in stay.",
        restart: "Restart Now", notNow: "Not Now", menuRow: "Restart Calendar Window for Touch ID…")
    static func pick(_ v: String?) -> PasskeyQuestion { v?.lowercased() == "b" ? restartFirst : benefit }
    static var current: PasskeyQuestion { pick(ProcessInfo.processInfo.environment["NEXTCAL_PASSKEY_WORDS"]) }
}

/// The passkey menu rows (EngineSwitch.swift picks one per state; the docs quote them).
enum PasskeyRows {
    static let waiting = "Touch ID sign-in: download starts soon"
    static let downloading = "Touch ID sign-in: downloading…"
    static let checking = "Touch ID sign-in: almost ready…"
    static let refused = "Touch ID sign-in: waiting for a safe download"
    static let tryAgain = "Touch ID sign-in: Try the Download Again"
}
