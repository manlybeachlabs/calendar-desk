import Cocoa

// MARK: - First run
// "Welcome to Calendar Desk": ONE window, ONE screen, ONE button. The button changes by itself as things get done:
//   1. Requirements missing: the window says exactly what will be installed; the button is "Install in Terminal".
//   2. Requirements there: the button is "Sign in to Google Calendar" (it opens the Calendar window on Google's sign-in page).
//   3. Signed in: "You're all set. ..." and a Done button (the window stays until the user closes it).
// The window checks every 2 seconds, so it moves on without any click. It opens by itself the first time the app runs and
// from Settings & More ("Set up Google Calendar…"). Re-opening it never repeats work that is already done.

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
    static let signInURL = URL(string: CalendarSetup.startURL)!
    static let timeout: TimeInterval = 600

    /// Blocking, off the main thread: makes sure what the source needs exists. Silent when nothing is missing.
    static func prepare() throws {
        if calendarSite() != nil { return }
        try CalendarSetup(log: { _ in }).run()
    }
    /// Shows the user where to sign in (the Calendar window on Google's sign-in page).
    static func openSignIn() { openInCalendarApp(signInURL) }
    /// Which session is on disk (the SAPISID cookie value, or the content of the test file); nil when there is none.
    static func fingerprint() -> String? {
        if let f = Config.envPath("NEXTCAL_FAKE_SESSION") { return try? String(contentsOf: f, encoding: .utf8) }
        guard let profile = calendarProfileDir() else { return nil }
        return (try? readSessionCookies(profile: profile))?.sapisid
    }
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
    let (from, to) = CalendarDesk.window()
    DispatchQueue.global(qos: .userInitiated).async {
        do {
            let events = try ICSProvider(source: address).fetch(from: from, to: to)
            writePrivate(Data(address.utf8), to: Config.icsURLFile)   // owner-only file, never shown
            FirstRun.markDone()   // a private address is a finished set-up too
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

/// Pure. "Step 2 of 4: Homebrew. Follow the steps in Terminal." from the script's step marker and the items it installs (script order);
/// nil when there is no marker yet or the marker names something that is not on the list.
func waitingStepNote(marker: String?, items: [Requirement]) -> String? {
    guard let m = marker, let r = Requirement(rawValue: m), let i = items.firstIndex(of: r) else { return nil }
    return r == .clt ? Strings.waitingStepApple(i + 1, of: items.count, r.name) : Strings.waitingStep(i + 1, of: items.count, r.name)
}
/// Pure. While the disk is nearly full the window waits by itself; once there is room it goes back to the install stage.
func stageAfterLowSpace(lowSpace: Bool) -> WelcomeStage? { lowSpace ? nil : .install }

final class FirstRunWindow: NSObject, NSWindowDelegate {
    static var shared: FirstRunWindow!

    /// Called after something changed that the menu bar must pick up (a new address, a sign-in).
    var onChanged: () -> Void = {}
    /// Which source the menu bar uses right now ("calendar-app", "ics" or nil).
    var currentSource: () -> String? = { nil }

    private var stage = WelcomeStage.signIn

    private var panel: NSWindow?
    private var iconView = NSImageView()
    private var titleLabel = NSTextField(labelWithString: "")
    private var lineLabel = NSTextField(wrappingLabelWithString: "")
    private var tileRow = NSStackView()
    private var smallLabel = NSTextField(wrappingLabelWithString: "")
    private var primary: NSButton = AccentButton(title: "", target: nil, action: nil)
    private var note = NSTextField(wrappingLabelWithString: "")
    private var noteRow = NSStackView()
    private var madeLink: LinkButton?
    private var spinner = NSProgressIndicator()
    private var mainStack = NSStackView()
    private var ticker: Timer?
    private var watchStarted = Date()
    private var installClicked = Date()
    private var sawInstaller = false
    private var errorText: String?
    /// The items the running install covers (script order), so a finished one keeps its tile and gets a tick.
    private var installItems: [Requirement] = []
    private var failureReason: String?
    private var spoken = ""
    /// After "Sign In Again…": the session that was on disk when the window opened. It does not count as a sign-in.
    private var staleSession: String?
    private var forcedSignIn = false

    static func show(forceSignIn: Bool = false) {
        if shared == nil { shared = FirstRunWindow() }
        shared.present(forceSignIn: forceSignIn)
    }
    /// Signed in now? After "Sign In Again…" the old cookie does not count; only a new one does.
    private func connectedNow() -> Bool {
        guard ConnectFlow.isConnected() else { return false }
        return welcomeConnected(cookiePresent: true, fingerprint: ConnectFlow.fingerprint(), stale: forcedSignIn ? staleSession : nil)
    }
    /// Tests (`--clipping`): builds the window and measures every text in the given stages.
    func clippingReport(stages: [WelcomeStage]) -> [String] {
        panel = build(); var out: [String] = []
        for st in stages {
            stage = st; errorText = nil; installItems = Requirements.missing(); render()
            guard let w = panel else { continue }
            out += clippingLines(in: w.contentView!, prefix: "welcome[\(st.rawValue)]")
        }
        return out
    }
    /// Tests (`--first-run-text`): the order of the parts in the window, top to bottom.
    func stackOrder() -> String {
        if panel == nil { panel = build() }
        return "ORDER: " + mainStack.arrangedSubviews.map { $0.accessibilityIdentifier() }.joined(separator: " ")
    }
    /// Tests (`--welcome-frames`): where the button and the tiles sit in the install stage, and how the button looks.
    func framesReport() -> [String] {
        panel = build(); stage = .install; errorText = nil; render()
        guard let w = panel, let content = w.contentView else { return [] }
        content.layoutSubtreeIfNeeded()
        let p = content.convert(primary.bounds, from: primary), t = content.convert(tileRow.bounds, from: tileRow)
        let accent = primary.bezelColor?.isEqual(Brand.accent) == true
        return ["primary.width=\(Int(primary.frame.width.rounded())) primary.y > tiles.y: \(p.minY > t.maxY ? "yes" : "NO") bezel=\(accent ? "accent" : "NOT accent") focusRing=\(primary.focusRingType == .none ? "none" : "default") window=\(Int(w.frame.width)) wide, title text \(w.titleVisibility == .hidden ? "hidden" : "shown")"]
    }
    static var isVisible: Bool { shared?.panel?.isVisible ?? false }

    // MARK: Window

    private func present(forceSignIn: Bool = false) {
        if panel == nil { panel = build() }
        errorText = nil; failureReason = nil
        let running = FileManager.default.fileExists(atPath: Requirements.runningMarker.path)
        let missing = !Requirements.missing().isEmpty
        forcedSignIn = forceSignIn && !missing; staleSession = forcedSignIn ? ConnectFlow.fingerprint() : nil
        stage = welcomeStartStage(forceSignIn: forcedSignIn, connected: ConnectFlow.isConnected(), privateAddress: currentSource() == "ics", missing: missing,
                                  scriptRunning: running, lowSpace: missing && FreeSpace.isLow(), fromDiskImage: Requirements.runsFromDiskImageNow())
        if stage == .done { FirstRun.markDone() }
        if stage == .waiting { sawInstaller = true; installItems = Requirements.missing() } else { sawInstaller = false }
        render()
        panel?.center()
        (panel as? AppWindow)?.presentInFront()
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.tick() }
    }

    /// Closed windows are dropped (views, images); "Set Up Calendar Desk…" builds a fresh one.
    func windowWillClose(_ notification: Notification) {
        ticker?.invalidate(); ticker = nil
        DispatchQueue.main.async { [weak self] in self?.panel?.delegate = nil; self?.panel = nil }   // after the window has finished closing
        scheduleMemoryRelief()
    }

    /// The first stage when requirements are missing: the tiles, or the friendly free-space message when the disk is nearly full.
    private func installStage() -> WelcomeStage { FreeSpace.isLow() ? .lowSpace : .install }

    private func build() -> NSWindow {
        iconView = NSImageView(image: appIconImage(points: 64)); iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.widthAnchor.constraint(equalToConstant: 64).isActive = true
        iconView.heightAnchor.constraint(equalToConstant: 64).isActive = true
        iconView.setAccessibilityIdentifier("icon"); iconView.setAccessibilityElement(false)
        titleLabel = label(Strings.welcomeTitle, size: 24, weight: .bold); titleLabel.setAccessibilityIdentifier("title")
        lineLabel.font = .systemFont(ofSize: 14); lineLabel.textColor = .secondaryLabelColor; lineLabel.alignment = .center
        lineLabel.preferredMaxLayoutWidth = 380; lineLabel.isSelectable = false; lineLabel.setAccessibilityIdentifier("line")

        tileRow.orientation = .horizontal; tileRow.spacing = 4; tileRow.alignment = .top; tileRow.setAccessibilityIdentifier("tiles")
        smallLabel.alignment = .center; smallLabel.preferredMaxLayoutWidth = 380; smallLabel.isSelectable = false
        smallLabel.font = .systemFont(ofSize: 11); smallLabel.textColor = .secondaryLabelColor; smallLabel.setAccessibilityIdentifier("small")

        primary.bezelStyle = .rounded; primary.controlSize = .large; primary.keyEquivalent = "\r"
        primary.bezelColor = Brand.accent; primary.contentTintColor = .white   // the focus ring stays on (default)
        primary.translatesAutoresizingMaskIntoConstraints = false
        primary.widthAnchor.constraint(equalToConstant: 260).isActive = true
        primary.target = self; primary.action = #selector(primaryClicked); primary.setAccessibilityIdentifier("primary")

        spinner.style = .spinning; spinner.controlSize = .small; spinner.isDisplayedWhenStopped = false
        note.font = .systemFont(ofSize: 12); note.textColor = .secondaryLabelColor; note.alignment = .center
        note.preferredMaxLayoutWidth = 380; note.isSelectable = false
        note.setAccessibilityIdentifier("note-text")
        noteRow = NSStackView(views: [spinner, note]); noteRow.orientation = .horizontal; noteRow.spacing = 6; noteRow.alignment = .centerY
        noteRow.setAccessibilityIdentifier("note")

        let made = LinkButton(title: "Made by \(Brand.name)", url: BrandLinks.firstRunWebsite, id: "made", size: 11, quiet: true)
        madeLink = made

        let stack = NSStackView(views: [iconView, titleLabel, lineLabel, primary, noteRow, tileRow, smallLabel, made])
        mainStack = stack
        stack.orientation = .vertical; stack.alignment = .centerX; stack.spacing = 10
        stack.setCustomSpacing(12, after: iconView); stack.setCustomSpacing(4, after: titleLabel); stack.setCustomSpacing(20, after: lineLabel)
        stack.setCustomSpacing(6, after: primary); stack.setCustomSpacing(20, after: noteRow)
        stack.setCustomSpacing(12, after: tileRow); stack.setCustomSpacing(16, after: smallLabel)
        stack.edgeInsets = NSEdgeInsets(top: 24, left: 28, bottom: 20, right: 28)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let w = AppWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 400), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = Strings.welcomeTitle           // stays for the Window menu and VoiceOver
        w.titleVisibility = .hidden              // the heading below says it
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

    /// One tile: a 32 pt coloured rounded square with a symbol drawn by us (never a real logo), the tool's name and a one-line caption.
    /// `installed`: a green tick at its top-right corner. `dim`: not reached yet (half transparent).
    private func tileView(_ r: Requirement, installed: Bool, dim: Bool) -> NSView {
        let square = NSView(); square.wantsLayer = true
        square.layer?.backgroundColor = r.tileColor.cgColor; square.layer?.cornerRadius = 8
        square.translatesAutoresizingMaskIntoConstraints = false
        square.widthAnchor.constraint(equalToConstant: 32).isActive = true
        square.heightAnchor.constraint(equalToConstant: 32).isActive = true
        let sym = NSImage(systemSymbolName: r.symbol, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 15, weight: .semibold).applying(.init(paletteColors: [.white])))
        let iv = NSImageView(image: sym ?? NSImage()); iv.translatesAutoresizingMaskIntoConstraints = false
        square.addSubview(iv)
        NSLayoutConstraint.activate([iv.centerXAnchor.constraint(equalTo: square.centerXAnchor), iv.centerYAnchor.constraint(equalTo: square.centerYAnchor)])
        if installed {
            let tick = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 12, weight: .regular).applying(.init(paletteColors: [.white, .systemGreen])))
            let tv = NSImageView(image: tick ?? NSImage()); tv.translatesAutoresizingMaskIntoConstraints = false
            square.addSubview(tv)
            NSLayoutConstraint.activate([tv.centerXAnchor.constraint(equalTo: square.trailingAnchor, constant: -1), tv.centerYAnchor.constraint(equalTo: square.topAnchor, constant: 1)])
            square.layer?.masksToBounds = false
        }
        let name = label(r.name, size: 11, weight: .semibold, wrap: true); name.preferredMaxLayoutWidth = 108; name.alignment = .center
        let cap = label(r.caption, size: 11, color: .secondaryLabelColor, wrap: true); cap.preferredMaxLayoutWidth = 108; cap.alignment = .center
        name.heightAnchor.constraint(equalToConstant: 28).isActive = true   // room for two lines in every tile, so the row lines up
        cap.setContentCompressionResistancePriority(.required, for: .vertical)
        name.setContentCompressionResistancePriority(.required, for: .vertical)
        let v = NSStackView(views: [square, name, cap]); v.orientation = .vertical; v.alignment = .centerX; v.spacing = 2
        v.setCustomSpacing(6, after: square)
        v.widthAnchor.constraint(equalToConstant: 112).isActive = true
        v.setAccessibilityLabel("\(r.name). \(r.caption)" + (installed ? ". Installed" : ""))
        v.alphaValue = dim ? 0.5 : 1
        return v
    }

    /// Shows the current stage: the strings come from `Strings.look` (one table, word-counted by the tests).
    private func render() {
        let missing = Requirements.missing()
        let items = stage == .waiting ? installItems : missing
        let marker = (try? String(contentsOf: Requirements.stepMarker, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
        let look = Strings.look(stage, missing: items, step: waitingStepNote(marker: marker, items: items), failure: failureReason, returning: FirstRun.isDone)
        lineLabel.stringValue = look.line ?? ""; lineLabel.isHidden = look.line == nil
        let current = marker.flatMap { Requirement(rawValue: $0) }.flatMap { items.firstIndex(of: $0) }
        tileRow.arrangedSubviews.forEach { tileRow.removeArrangedSubview($0); $0.removeFromSuperview() }
        for (i, r) in look.tiles.enumerated() {
            let installed = stage == .waiting && !missing.contains(r)
            let reached = i <= (current ?? 0)
            let dim = stage == .waiting && !installed && !reached
            tileRow.addArrangedSubview(tileView(r, installed: installed, dim: dim))
        }
        tileRow.isHidden = look.tiles.isEmpty
        smallLabel.stringValue = look.smallPrint ?? ""; smallLabel.isHidden = look.smallPrint == nil
        if let b = look.button { primary.title = b; primary.isEnabled = look.buttonEnabled; primary.isHidden = false } else { primary.isHidden = true }
        note.stringValue = errorText ?? look.note ?? ""
        note.textColor = errorText != nil ? .systemRed : .secondaryLabelColor
        note.font = .systemFont(ofSize: 12)
        lineLabel.font = stage == .done ? .systemFont(ofSize: 15, weight: .medium) : .systemFont(ofSize: 14)
        lineLabel.textColor = stage == .done ? .labelColor : .secondaryLabelColor
        if look.busy && errorText == nil { spinner.startAnimation(nil) } else { spinner.stopAnimation(nil) }
        noteRow.isHidden = note.stringValue.isEmpty
        mainStack.setCustomSpacing(noteRow.isHidden ? 12 : 6, after: primary)
        fit()
        announce(look.line, note.stringValue)
    }

    /// VoiceOver says a changed line or note without the user having to find it.
    private func announce(_ line: String?, _ noteText: String) {
        let text = [line ?? "", noteText].filter { !$0.isEmpty }.joined(separator: " ")
        guard text != spoken, !text.isEmpty else { return }
        spoken = text
        guard panel?.isVisible == true else { return }
        NSAccessibility.post(element: lineLabel, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    private func fail(_ text: String) { errorText = text; render() }

    // MARK: Every 2 seconds

    private func tick() {
        switch stage {
        case .install, .installFailed, .lowSpace, .waiting:
            if Requirements.missing().isEmpty { requirementsInstalled(); return }
            if stage == .lowSpace, let next = stageAfterLowSpace(lowSpace: FreeSpace.isLow()) { stage = next; render(); return }
            if stage == .waiting {
                let running = FileManager.default.fileExists(atPath: Requirements.runningMarker.path)
                sawInstaller = installerSeen(before: sawInstaller, running: running, startedMarker: FileManager.default.fileExists(atPath: Requirements.startedMarker.path))
                // The script ended (or Terminal was closed) and something is still missing: say so once, plainly.
                if let next = stageAfterWaiting(missing: true, scriptSeen: sawInstaller, scriptRunning: running, secondsSinceClick: Date().timeIntervalSince(installClicked), lowSpace: FreeSpace.isLow()) {
                    failureReason = Requirements.lastFailure(); stage = next; render()
                } else { render() }   // the step and the ticks move on
            }
        case .signIn, .watching, .stillWaiting:
            if stage == .watching, Date().timeIntervalSince(watchStarted) > ConnectFlow.timeout { stage = .stillWaiting; errorText = nil; render(); return }
            if stage == .signIn, !Requirements.missing().isEmpty { stage = installStage(); render(); return }   // something was removed meanwhile
            DispatchQueue.global(qos: .utility).async {
                let connected = self.connectedNow()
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
        forcedSignIn = false; staleSession = nil
        FirstRun.markDone()   // the set-up is finished: from now on the Welcome window only opens on request
        stage = .done; errorText = nil; render()
        LiveGuardStore.reset()   // a new sign-in by the user starts fresh: no pause from earlier refusals
        try? FileManager.default.removeItem(at: FirstRun.installRequestedFlag)
        onChanged()
        // the window stays until Done (or Esc); the sign-in page was in front, so bring this one back after a second
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in (self?.panel as? AppWindow)?.presentInFront() }
    }

    // MARK: The button

    @objc private func primaryClicked() {
        errorText = nil
        switch stage {
        case .install, .installFailed: installInTerminal()
        case .waiting: NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app"))
        case .lowSpace: if let u = URL(string: Strings.storageURL) { NSWorkspace.shared.open(u) }
        case .signIn, .watching, .stillWaiting: signIn()
        case .done: panel?.close()
        default: break
        }
    }

    private func installInTerminal() {
        Requirements.clearMarkers()   // started, step and failed markers, before the script can create it again
        guard Requirements.writeAndOpenInstaller() else { fail(Strings.errorInstaller); return }
        writePrivate(Data("1\n".utf8), to: FirstRun.installRequestedFlag)
        installClicked = Date(); sawInstaller = false; failureReason = nil
        installItems = Requirements.missing()
        stage = .waiting; render()
    }

    private func signIn() {
        if connectedNow() { signedIn(); return }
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
