import Cocoa

// MARK: - First run
// "Welcome to Manly Calendar": ONE window, ONE screen, ONE button. The button changes by itself as things get done:
//   1. Requirements missing: the window says exactly what will be installed; the button is "Install in Terminal".
//   2. Requirements there: the button is "Sign in to Google Calendar" (it opens the Calendar window on Google's sign-in page).
//   3. Signed in: "You're set. ..." and the window closes.
// The window checks every 2 seconds, so it moves on without any click. It opens by itself the first time the app runs and
// from Settings & About ("Set up Google Calendar…"). Re-opening it never repeats work that is already done.

enum FirstRun {
    static var isDone: Bool { FileManager.default.fileExists(atPath: Config.firstRunFlag.path) }
    static func markDone() { writePrivate(Data("1\n".utf8), to: Config.firstRunFlag) }

    /// Set when the user asked for the Terminal install, until they are signed in: the Welcome window comes back after it.
    static var installRequestedFlag: URL { Config.dir.appendingPathComponent("install-requested") }
    static var installRequested: Bool { FileManager.default.fileExists(atPath: installRequestedFlag.path) }
}

/// Where the data comes from, behind four small members, so the button can be swapped for another source (for example the
/// macOS Calendar) without touching the layout of the window.
enum ConnectFlow {
    static let buttonTitle = Strings.signInButton
    static let signInURL = URL(string: CalendarSetup.startURL)!
    static let timeout: TimeInterval = 600

    /// Blocking, off the main thread: makes sure what the source needs exists. Silent when nothing is missing.
    static func prepare() throws {
        if calendarSite() != nil { return }
        try CalendarSetup(log: { _ in }).run()
    }
    /// Shows the user where to sign in (the Calendar window on Google's sign-in page).
    static func openSignIn() { openInCalendarApp(signInURL) }
    /// True when the sign-in has happened. NEXTCAL_FAKE_SESSION=<file> (tests): true as soon as that file exists.
    static func isConnected() -> Bool {
        if let f = Config.envPath("NEXTCAL_FAKE_SESSION") { return FileManager.default.fileExists(atPath: f.path) }
        guard let profile = calendarProfileDir() else { return false }
        return (try? readSessionCookies(profile: profile)) != nil
    }
}

/// Google's "Secret address in iCal format". NEXTCAL_ALLOW_ANY_ICS=1 (tests only) also accepts a file path, file:// or any http(s) address.
func isAcceptableICSAddress(_ s: String) -> Bool {
    if s.hasPrefix("https://calendar.google.com/calendar/ical/"), s.hasSuffix(".ics") { return true }
    guard ProcessInfo.processInfo.environment["NEXTCAL_ALLOW_ANY_ICS"] == "1" else { return false }
    return s.hasPrefix("http://") || s.hasPrefix("https://") || s.hasPrefix("file://") || s.hasPrefix("/")
}

/// Saves and checks a calendar address: reads it once, stores it privately only if it works. Calls back on the main thread.
func connectAddress(_ address: String, done: @escaping (Result<Int, Error>) -> Void) {
    let (from, to) = ManlyCalendar.window()
    DispatchQueue.global(qos: .userInitiated).async {
        do {
            let events = try ICSProvider(source: address).fetch(from: from, to: to)
            writePrivate(Data(address.utf8), to: Config.icsURLFile)   // owner-only file, never shown
            DispatchQueue.main.async { done(.success(events.count)) }
        } catch {
            logDetail("calendar address: \(error.localizedDescription)")
            DispatchQueue.main.async { done(.failure(error)) }
        }
    }
}

/// Technical detail for people who debug: goes to a log file in the settings folder, never into a window.
private var lastLoggedDetail = ""
func logDetail(_ text: String) {
    if text == lastLoggedDetail { return }   // the same failure every few minutes is logged once
    lastLoggedDetail = text
    let f = Config.dir.appendingPathComponent("manly-calendar.log")
    Config.ensureDir()
    let line = ISO8601DateFormatter().string(from: Date()) + " " + text + "\n"
    if let h = try? FileHandle(forWritingTo: f) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() }
    else { FileManager.default.createFile(atPath: f.path, contents: Data(line.utf8), attributes: [.posixPermissions: 0o600]) }
}

func eventCountText(_ n: Int) -> String { "\(n) event" + (n == 1 ? "" : "s") }

final class FirstRunWindow: NSObject, NSWindowDelegate {
    static var shared: FirstRunWindow!

    /// Called after something changed that the menu bar must pick up (a new address, a sign-in).
    var onChanged: () -> Void = {}
    /// Which source the menu bar uses right now ("calendar-app", "ics" or nil).
    var currentSource: () -> String? = { nil }

    private var stage = WelcomeStage.signIn

    private var panel: NSWindow?
    private var lineLabel = NSTextField(wrappingLabelWithString: "")
    private var tileRow = NSStackView()
    private var reassureLabel = NSTextField(wrappingLabelWithString: "")
    private var footerLabel = NSTextField(wrappingLabelWithString: "")
    private var primary = NSButton(title: "", target: nil, action: nil)
    private var note = NSTextField(wrappingLabelWithString: "")
    private var noteRow = NSStackView()
    private var spinner = NSProgressIndicator()
    private var ticker: Timer?
    private var watchStarted = Date()
    private var installClicked = Date()
    private var sawInstaller = false
    private var errorText: String?

    static func show() {
        if shared == nil { shared = FirstRunWindow() }
        shared.present()
    }
    /// Tests (`--clipping`): builds the window and measures every text in the given stages.
    func clippingReport(stages: [WelcomeStage]) -> [String] {
        panel = build(); var out: [String] = []
        for st in stages {
            stage = st; errorText = nil; render()
            guard let w = panel else { continue }
            out += clippingLines(in: w.contentView!, prefix: "welcome[\(st.rawValue)]")
        }
        return out
    }
    static var isVisible: Bool { shared?.panel?.isVisible ?? false }

    // MARK: Window

    private func present() {
        if panel == nil { panel = build() }
        errorText = nil
        if ConnectFlow.isConnected() || currentSource() == "ics" { stage = .done }
        else if !Requirements.missing().isEmpty { stage = FileManager.default.fileExists(atPath: Requirements.runningMarker.path) ? .waiting : installStage(); sawInstaller = stage == .waiting }
        else { stage = .signIn }
        render()
        panel?.center()
        (panel as? AppWindow)?.presentInFront()
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.tick() }
    }

    /// Closed windows are dropped (views, images); "Set up Google Calendar…" builds a fresh one.
    func windowWillClose(_ notification: Notification) {
        ticker?.invalidate(); ticker = nil
        DispatchQueue.main.async { [weak self] in self?.panel?.delegate = nil; self?.panel = nil }   // after the window has finished closing
        scheduleMemoryRelief()
    }

    /// The first stage when requirements are missing: the tiles, or the friendly free-space message when the disk is nearly full.
    private func installStage() -> WelcomeStage { FreeSpace.isLow() ? .lowSpace : .install }

    private func build() -> NSWindow {
        let icon = NSImageView(image: appIconImage(points: 72)); icon.imageScaling = .scaleProportionallyUpOrDown
        icon.widthAnchor.constraint(equalToConstant: 72).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 72).isActive = true
        let title = label(Strings.welcomeTitle, size: 24, weight: .bold)
        lineLabel.font = .systemFont(ofSize: 14); lineLabel.textColor = .secondaryLabelColor; lineLabel.alignment = .center
        lineLabel.preferredMaxLayoutWidth = 380; lineLabel.isSelectable = false; lineLabel.setAccessibilityIdentifier("line")

        tileRow.orientation = .horizontal; tileRow.spacing = 8; tileRow.alignment = .top; tileRow.setAccessibilityIdentifier("tiles")
        for l in [reassureLabel, footerLabel] {
            l.alignment = .center; l.preferredMaxLayoutWidth = 380; l.isSelectable = false
        }
        reassureLabel.font = .systemFont(ofSize: 13, weight: .medium); reassureLabel.textColor = .labelColor
        footerLabel.font = .systemFont(ofSize: 12); footerLabel.textColor = .secondaryLabelColor

        primary.bezelStyle = .rounded; primary.controlSize = .large; primary.keyEquivalent = "\r"; primary.focusRingType = .none   // the default button is already highlighted
        primary.target = self; primary.action = #selector(primaryClicked); primary.setAccessibilityIdentifier("primary")

        spinner.style = .spinning; spinner.controlSize = .small; spinner.isDisplayedWhenStopped = false
        note.font = .systemFont(ofSize: 12); note.textColor = .secondaryLabelColor; note.alignment = .center
        note.preferredMaxLayoutWidth = 380; note.isSelectable = false
        note.setAccessibilityIdentifier("note")
        noteRow = NSStackView(views: [spinner, note]); noteRow.orientation = .horizontal; noteRow.spacing = 6; noteRow.alignment = .centerY

        let made = LinkButton(title: "Made by \(Brand.name)", url: BrandLinks.firstRunWebsite, id: "made-by", size: 11)

        let stack = NSStackView(views: [icon, title, lineLabel, tileRow, reassureLabel, footerLabel, primary, noteRow, made])
        stack.orientation = .vertical; stack.alignment = .centerX; stack.spacing = 10
        stack.setCustomSpacing(14, after: icon); stack.setCustomSpacing(4, after: title); stack.setCustomSpacing(18, after: lineLabel)
        stack.setCustomSpacing(16, after: tileRow); stack.setCustomSpacing(4, after: reassureLabel); stack.setCustomSpacing(18, after: footerLabel); stack.setCustomSpacing(12, after: primary); stack.setCustomSpacing(26, after: noteRow)
        stack.edgeInsets = NSEdgeInsets(top: 30, left: 28, bottom: 20, right: 28)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let w = AppWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 400), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = Strings.welcomeTitle
        w.initialFirstResponder = primary
        w.isReleasedWhenClosed = false
        w.delegate = self
        let content = NSView()
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor), stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor), stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            content.widthAnchor.constraint(equalToConstant: 520),
        ])
        w.contentView = content
        w.setContentSize(NSSize(width: 520, height: stack.fittingSize.height))
        return w
    }

    /// The window follows its content; the top edge stays where it was.
    private func fit() {
        guard let w = panel, let stack = w.contentView?.subviews.first else { return }
        w.contentView?.layoutSubtreeIfNeeded()
        let old = w.frame
        w.setContentSize(NSSize(width: 520, height: stack.fittingSize.height))
        var f = w.frame; f.origin.x = old.origin.x; f.origin.y = old.maxY - f.height
        w.setFrame(f, display: true, animate: false)
    }

    /// One tile: a coloured rounded square with a symbol drawn by us (never a real logo), the tool's name and a short caption.
    private func tileView(_ r: Requirement) -> NSView {
        let square = NSView(); square.wantsLayer = true
        square.layer?.backgroundColor = r.tileColor.cgColor; square.layer?.cornerRadius = 16
        square.translatesAutoresizingMaskIntoConstraints = false
        square.widthAnchor.constraint(equalToConstant: 64).isActive = true
        square.heightAnchor.constraint(equalToConstant: 64).isActive = true
        let sym = NSImage(systemSymbolName: r.symbol, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 28, weight: .semibold).applying(.init(paletteColors: [.white])))
        let iv = NSImageView(image: sym ?? NSImage()); iv.translatesAutoresizingMaskIntoConstraints = false
        square.addSubview(iv)
        NSLayoutConstraint.activate([iv.centerXAnchor.constraint(equalTo: square.centerXAnchor), iv.centerYAnchor.constraint(equalTo: square.centerYAnchor)])
        let name = label(r.name, size: 12, weight: .semibold, wrap: true); name.preferredMaxLayoutWidth = 104
        let cap = label(r.caption, size: 11, color: .secondaryLabelColor, wrap: true); cap.preferredMaxLayoutWidth = 104
        name.heightAnchor.constraint(equalToConstant: 32).isActive = true   // room for two lines in every tile, so the row lines up
        cap.setContentCompressionResistancePriority(.required, for: .vertical)   // the caption wraps and takes the height its text needs
        name.setContentCompressionResistancePriority(.required, for: .vertical)
        let v = NSStackView(views: [square, name, cap]); v.orientation = .vertical; v.alignment = .centerX; v.spacing = 2
        v.setCustomSpacing(8, after: square)
        v.widthAnchor.constraint(equalToConstant: 108).isActive = true
        v.setAccessibilityLabel("\(r.name). \(r.caption)")
        return v
    }

    /// Shows the current stage: the strings come from `Strings.look` (one table, word-counted by the tests).
    private func render() {
        let look = Strings.look(stage, missing: Requirements.missing())
        lineLabel.stringValue = look.line ?? ""; lineLabel.isHidden = look.line == nil
        tileRow.arrangedSubviews.forEach { tileRow.removeArrangedSubview($0); $0.removeFromSuperview() }
        look.tiles.forEach { tileRow.addArrangedSubview(tileView($0)) }
        tileRow.isHidden = look.tiles.isEmpty
        reassureLabel.stringValue = look.reassure ?? ""; reassureLabel.isHidden = look.reassure == nil
        footerLabel.stringValue = look.footer ?? ""; footerLabel.isHidden = look.footer == nil
        if let b = look.button { primary.title = b; primary.isEnabled = look.buttonEnabled; primary.isHidden = false } else { primary.isHidden = true }
        note.stringValue = errorText ?? look.note ?? ""
        note.textColor = errorText != nil ? .systemRed : .secondaryLabelColor
        note.font = .systemFont(ofSize: 12)
        lineLabel.font = stage == .done ? .systemFont(ofSize: 15, weight: .medium) : .systemFont(ofSize: 14)
        lineLabel.textColor = stage == .done ? .labelColor : .secondaryLabelColor
        if look.busy && errorText == nil { spinner.startAnimation(nil) } else { spinner.stopAnimation(nil) }
        noteRow.isHidden = note.stringValue.isEmpty
        fit()
    }

    private func fail(_ text: String) { errorText = text; render() }

    // MARK: Every 2 seconds

    private func tick() {
        switch stage {
        case .install, .installFailed, .lowSpace, .waiting:
            if Requirements.missing().isEmpty { requirementsInstalled(); return }
            if stage == .waiting {
                let running = FileManager.default.fileExists(atPath: Requirements.runningMarker.path)
                sawInstaller = installerSeen(before: sawInstaller, running: running, startedMarker: FileManager.default.fileExists(atPath: Requirements.startedMarker.path))
                // Terminal was closed before the script finished (or never started): the button is available again
                // The script ended (or Terminal was closed) and something is still missing: say so once, plainly.
                if let next = stageAfterWaiting(missing: true, scriptSeen: sawInstaller, scriptRunning: running, secondsSinceClick: Date().timeIntervalSince(installClicked), lowSpace: FreeSpace.isLow()) { stage = next; render() }
            }
        case .signIn, .watching, .stillWaiting:
            if stage == .watching, Date().timeIntervalSince(watchStarted) > ConnectFlow.timeout { stage = .stillWaiting; errorText = nil; render(); return }
            if stage == .signIn, !Requirements.missing().isEmpty { stage = installStage(); render(); return }   // something was removed meanwhile
            DispatchQueue.global(qos: .utility).async {
                let connected = ConnectFlow.isConnected()
                DispatchQueue.main.async { if connected, self.stage == .signIn || self.stage == .watching || self.stage == .stillWaiting { self.signedIn() } }
            }
        default: break
        }
    }

    /// The installation finished while the window was open: come to the front, say so for 2 seconds, then offer the sign-in.
    private func requirementsInstalled() {
        (panel as? AppWindow)?.presentInFront()
        stage = .flash; errorText = nil; render()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self = self, self.stage == .flash else { return }
            self.stage = .signIn; self.render()
        }
    }

    private func signedIn() {
        stage = .done; errorText = nil; render()
        LiveGuardStore.reset()   // a new sign-in by the user starts fresh: no pause from earlier refusals
        try? FileManager.default.removeItem(at: FirstRun.installRequestedFlag)
        onChanged()
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.panel?.close() }
    }

    // MARK: The button

    @objc private func primaryClicked() {
        errorText = nil
        switch stage {
        case .install, .installFailed: installInTerminal()
        case .lowSpace: stage = installStage(); render()   // "Check again"
        case .signIn, .watching, .stillWaiting: signIn()
        default: break
        }
    }

    private func installInTerminal() {
        try? FileManager.default.removeItem(at: Requirements.startedMarker)   // before the script can create it again
        guard Requirements.writeAndOpenInstaller() else { fail(Strings.errorInstaller); return }
        writePrivate(Data("1\n".utf8), to: FirstRun.installRequestedFlag)
        installClicked = Date(); sawInstaller = false
        stage = .waiting; render()
    }

    private func signIn() {
        if ConnectFlow.isConnected() { signedIn(); return }
        stage = .preparing; render()
        DispatchQueue.global(qos: .userInitiated).async {
            var missingHelper = false, problem: String?
            do { try ConnectFlow.prepare() }
            catch SetupFailure.needsFirefoxPWA { missingHelper = true }
            catch { problem = error.localizedDescription }
            DispatchQueue.main.async {
                if missingHelper { self.stage = self.installStage(); self.render(); return }
                if let p = problem {
                    logDetail("sign-in: could not set up the Calendar app: \(p)")
                    self.stage = .signIn; self.fail(Strings.errorOpen); return
                }
                self.onChanged()
                ConnectFlow.openSignIn()
                self.watchStarted = Date()
                self.stage = .watching; self.render()
            }
        }
    }
}
