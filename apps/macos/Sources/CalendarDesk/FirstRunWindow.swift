import Cocoa

// MARK: - First run
// "Welcome to Calendar Desk": ONE window, ONE screen, ONE button. The button changes by itself as things get done:
//   1. Requirements missing: the window says exactly what will be installed; the button is "Install". It switches the same window to an
//      installing stage: a checklist, one progress bar and a read-only console that shows the setup script live (SetupConsole.swift).
//      "Open in Terminal instead" runs the same script in Terminal.app (the .waiting stage follows it by marker files).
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

/// Where the data comes from, behind three small members, so the button can be swapped for another source (for example the
/// macOS Calendar) without touching the layout of the window. What the source needs is made by CalendarPrep (in the background
/// during the Install step).
enum ConnectFlow {
    static let signInURL = URL(string: CalendarSetup.startURL)!
    static let timeout: TimeInterval = 600

    /// Shows the user where to sign in (the Calendar window on Google's sign-in page).
    static func openSignIn() { openInCalendarApp(signInURL, prepChecked: true) }   // only after the preparation ended (FirstRunWindow.signIn)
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

/// Technical detail for people who debug: goes to a log file in the settings folder, never into a window.
private var lastLoggedDetail = ""
func logDetail(_ raw: String) {
    // every line goes through the problem report's filter before it reaches the disk: an error text can carry an email
    // address, the home folder or a link (seen: the early preparation's failure)
    let text = Scrubber.line(raw)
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
    // "clt-window": the script fell back to Apple's own installer window (the softwareupdate route opens none)
    guard let m = marker, let r = Requirement(rawValue: m == "clt-window" ? "clt" : m), let i = items.firstIndex(of: r) else { return nil }
    return m == "clt-window" ? Strings.waitingStepApple(i + 1, of: items.count, r.name) : Strings.waitingStep(i + 1, of: items.count, r.name)
}
/// Pure. Stages a reopen of Calendar Desk leaves as they are (a sign-in under way, the tools being installed).
func keepsGoingOnReopen(_ stage: WelcomeStage) -> Bool { [.preparing, .watching, .installing].contains(stage) }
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
    private var primary: NSButton = WelcomeButton(title: "", target: nil, action: nil)
    private var note = NSTextField(wrappingLabelWithString: "")
    private var noteRow = NSStackView()
    private var noteBox = NSView()          // the pill behind an error note
    private var errorIcon = NSImageView()
    private var reportButton = NSButton(title: Strings.reportLink, target: nil, action: nil)   // "Report a Problem…" under every error row
    private var lastRenderedStage: WelcomeStage?
    private var noteArea = NSStackView()   // the quiet lines under the button: the note (with its spinner) and the password explanation
    private var whyLabel = NSTextField(wrappingLabelWithString: "")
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
    /// After "Sign In Again…" with the same cookie: a live read that worked after this moment counts as signed in.
    private var liveReadSince = Date()
    private var ticks = 0
    /// The note of the preparing stage: which part of the Calendar window is being made, or that it is made again after a failure.
    private var prepNote: String?
    // The installing stage
    private var installingView = NSStackView()
    private var checklist = NSStackView()
    private var bar = WelcomeProgressBar()
    private var percentLabel = NSTextField(labelWithString: "0 %")
    private var statusLabel = NSTextField(labelWithString: "")
    private var appleButton = NSButton(title: Strings.showAppleButton, target: nil, action: nil)
    private var askedPassword = false
    private var paneScroll = NSScrollView()
    private var paneText = NSTextView()
    private var detailsToggle = NSButton(title: Strings.hideDetails, target: nil, action: nil)
    private var terminalLink = NSButton(title: Strings.openInTerminal, target: nil, action: nil)
    private var cancelButton = NSButton(title: Strings.cancelButton, target: nil, action: nil)
    private var detailsShown = false
    private var paneRevision = -1
    private var paneTimer: Timer?
    private var switchToTerminal = false
    /// The reason the last in-window setup stopped while the window was closed: the next opening says it.
    private var pendingFailure: String?
    private var checklistSignature = ""
    /// Set by the menu bar part: asks for a live read now, and says whether one worked after the given moment.
    var requestRead: () -> Void = {}
    var readWorked: (Date) -> Bool = { _ in false }

    /// The setup reached the administrator steps (the Install screen said they would come, and why): bring the window up and let
    /// macOS show its own password window.
    static func adminAsked() {
        if shared == nil { shared = FirstRunWindow() }
        if shared.panel == nil { shared.present(forceSignIn: false) } else { (shared.panel as? AppWindow)?.presentInFront() }
        shared.renderInstalling(force: true)
        AdminSteps.request()
    }
    static func show(forceSignIn: Bool = false) {
        if shared == nil { shared = FirstRunWindow() }
        // A sign-in or a setup in progress is not started over by a reopen: the Calendar window says hello with an `open` when it
        // starts (that reopened Calendar Desk, rebuilt this window over Google's sign-in page and lost "Waiting for you to sign in").
        // (while waiting for the sign-in, only as long as the Calendar window is up: closed, this window comes back as usual)
        let calendarUp = calendarSite().flatMap { runningPID(siteID: $0.id) }.map { calendarWindowState(pid: $0) == .visible } ?? false
        if !forceSignIn, shared.panel != nil, keepsGoingOnReopen(shared.stage), shared.stage != .watching || calendarUp {
            if shared.stage != .watching { (shared.panel as? AppWindow)?.presentInFront() }   // while waiting it stays out of the sign-in's way
            return
        }
        shared.present(forceSignIn: forceSignIn)
    }
    /// Signed in now? After "Sign In Again…" the old cookie does not count; only a new one does.
    private func connectedNow() -> Bool {
        guard ConnectFlow.isConnected() else { return false }
        return welcomeConnected(cookiePresent: true, fingerprint: ConnectFlow.fingerprint(), stale: forcedSignIn ? staleSession : nil,
                                liveReadOK: forcedSignIn && readWorked(liveReadSince))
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
        return "ORDER: " + mainStack.arrangedSubviews.map { $0.accessibilityIdentifier() }.filter { $0 != "installing" }.joined(separator: " ")   // the installing stage has a view of its own (hidden in the stages listed here)
    }
    /// Tests (`--welcome-frames`): where the button and the tiles sit in the install stage, and how the button looks.
    func framesReport() -> [String] {
        panel = build(); stage = .install; errorText = nil; render()
        guard let w = panel, let content = w.contentView else { return [] }
        content.layoutSubtreeIfNeeded()
        let p = content.convert(primary.bounds, from: primary)
        let centred = abs(p.midX - content.bounds.midX) <= 1
        return ["primary.width=\(Int(primary.frame.width.rounded())) centred=\(centred ? "yes" : "NO") fill=white label=brand focusRing=\(primary.focusRingType == .none ? "none" : "default") window=\(Int(w.frame.width)) wide, title text \(w.titleVisibility == .hidden ? "hidden" : "shown")"]
    }
    static var isVisible: Bool { shared?.panel?.isVisible ?? false }

    // MARK: Window

    private func present(forceSignIn: Bool = false) {
        ProblemReport.welcomeStage = { [weak self] in self?.panel == nil ? nil : self?.stage.rawValue }
        if panel == nil { panel = build() }
        errorText = nil; failureReason = nil
        let running = FileManager.default.fileExists(atPath: Requirements.runningMarker.path)
        let missing = !Requirements.missing().isEmpty
        forcedSignIn = forceSignIn && !missing; staleSession = forcedSignIn ? ConnectFlow.fingerprint() : nil   // the cookie rule only applies when nothing is missing
        liveReadSince = Date(); ticks = 0
        stage = welcomeStartStage(forceSignIn: forceSignIn, connected: ConnectFlow.isConnected(), privateAddress: currentSource() == "ics", missing: missing,
                                  scriptRunning: running, lowSpace: missing && FreeSpace.isLow(), fromDiskImage: Requirements.runsFromDiskImageNow())
        if missing, SetupRunner.shared.running { stage = .installing; installItems = SetupRunner.shared.state.items }
        else if missing, let reason = pendingFailure, stage == .install { stage = .installFailed; failureReason = reason }
        pendingFailure = nil
        // Developer only (evidence pictures): NEXTCAL_FAKE_WELCOME=<stage>[:<detail>] opens the window at that stage. Install stages only
        // over the install stage (never over moveFirst or a running setup), sign-in stages only over the sign-in stage. See applyFakeStage.
        var fakeInstalling = false
        if let f = ProcessInfo.processInfo.environment["NEXTCAL_FAKE_WELCOME"] { fakeInstalling = applyFakeStage(f, missing: missing) }
        if stage == .done { FirstRun.markDone() }
        if stage == .signIn || stage == .installing || stage == .waiting { CalendarPrep.shared.start() }   // the Calendar window is made while the person reads or installs
        if stage == .waiting { sawInstaller = true; installItems = Requirements.missing() } else { sawInstaller = false }
        render()
        panel?.center()
        // From the disk image, the disk image's own window (Calendar Desk and Applications side by side) sits at the top left:
        // the Welcome window goes to the right of the screen so the Applications folder stays free to drop on.
        if stage == .moveFirst, let p = panel, let vis = (p.screen ?? NSScreen.main)?.visibleFrame {
            p.setFrameOrigin(NSPoint(x: vis.maxX - p.frame.width - 48, y: vis.midY - p.frame.height / 2))
        }
        (panel as? AppWindow)?.presentInFront()
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.tick() }
        if fakeInstalling { installInWindow() }   // runs NEXTCAL_FAKE_SETUP (a fake script) as if Install was pressed
    }

    /// Developer only (evidence pictures), NEXTCAL_FAKE_WELCOME:
    ///   over the install stage: install | installFailed:<reason> | installing (runs NEXTCAL_FAKE_SETUP) | waiting | lowSpace | install:error
    ///   over the sign-in stage: signIn | signIn:error | preparing[:<part>|again] | watching | stillWaiting | flash | done
    ///   moveFirst (anywhere). Returns true when the fake setup must be started.
    private func applyFakeStage(_ f: String, missing: Bool) -> Bool {
        let parts = f.split(separator: ":", maxSplits: 1).map(String.init)
        guard let first = parts.first, let st = WelcomeStage(rawValue: first) else { return false }
        let detail = parts.count > 1 ? parts[1] : nil
        let installGroup: [WelcomeStage] = [.install, .installFailed, .installing, .waiting, .lowSpace]
        let signInGroup: [WelcomeStage] = [.signIn, .preparing, .watching, .stillWaiting, .flash, .done]
        if st == .moveFirst { stage = .moveFirst; return false }
        if missing, stage == .install, installGroup.contains(st) {
            if st == .installing { return true }
            stage = st
            if st == .installFailed { failureReason = detail }
            if st == .waiting { writePrivate(Data("1\n".utf8), to: Requirements.runningMarker) }   // "the script runs in Terminal": keeps waiting
            if st == .install, detail == "error" { errorText = Strings.errorInstaller }
            return false
        }
        if !missing, stage == .signIn, signInGroup.contains(st) {
            stage = st
            if st == .signIn, detail == "error" { errorText = Strings.errorOpen }
            if st == .preparing { prepNote = detail == "again" ? Strings.preparingAgain : detail.flatMap(Int.init).map { Strings.preparingStep($0, of: CalendarPrep.parts) } }
            if st == .watching { watchStarted = Date() }
        }
        return false
    }

    /// Closed windows are dropped (views, images); "Set Up Calendar Desk…" builds a fresh one.
    func windowWillClose(_ notification: Notification) {
        ticker?.invalidate(); ticker = nil; paneTimer?.invalidate(); paneTimer = nil
        if stage == .moveFirst { DispatchQueue.main.async { NSApp.terminate(nil) } }   // the copy on the disk image can do nothing else; quitting lets the image be ejected
        DispatchQueue.main.async { [weak self] in self?.panel?.delegate = nil; self?.panel = nil }   // after the window has finished closing
        scheduleMemoryRelief()
    }

    /// The first stage when requirements are missing: the tiles, or the friendly free-space message when the disk is nearly full.
    private func installStage() -> WelcomeStage { FreeSpace.isLow() ? .lowSpace : .install }

    private func build() -> NSWindow {
        iconView = NSImageView(image: welcomeIcon()); iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.widthAnchor.constraint(equalToConstant: 72).isActive = true
        iconView.heightAnchor.constraint(equalToConstant: 72).isActive = true
        iconView.setAccessibilityIdentifier("icon"); iconView.setAccessibilityElement(false); iconView.cell?.setAccessibilityElement(false)   // decorative: VoiceOver starts at the welcome line
        iconView.wantsLayer = true
        let shadow = NSShadow(); shadow.shadowColor = NSColor.black.withAlphaComponent(0.25); shadow.shadowBlurRadius = 16; shadow.shadowOffset = NSSize(width: 0, height: -4)
        iconView.shadow = shadow
        titleLabel = label(Strings.welcomeTitle, size: 30, weight: .bold, color: .white, wrap: true)
        titleLabel.preferredMaxLayoutWidth = 460; titleLabel.setAccessibilityIdentifier("title")
        lineLabel.font = .systemFont(ofSize: 15); lineLabel.textColor = .white; lineLabel.alignment = .center
        lineLabel.preferredMaxLayoutWidth = 420; lineLabel.isSelectable = false; lineLabel.setAccessibilityIdentifier("line")

        tileRow.orientation = .horizontal; tileRow.spacing = 4; tileRow.alignment = .top; tileRow.setAccessibilityIdentifier("tiles")
        tileRow.setHuggingPriority(.required, for: .horizontal)
        smallLabel.alignment = .center; smallLabel.preferredMaxLayoutWidth = 420; smallLabel.isSelectable = false
        smallLabel.font = .systemFont(ofSize: 12); smallLabel.textColor = NSColor.white.withAlphaComponent(0.88); smallLabel.setAccessibilityIdentifier("small")

        primary.bezelColor = nil; primary.keyEquivalent = "\r"   // the focus ring stays on (default)
        primary.translatesAutoresizingMaskIntoConstraints = false
        primary.target = self; primary.action = #selector(primaryClicked); primary.setAccessibilityIdentifier("primary")

        spinner.style = .spinning; spinner.controlSize = .small; spinner.isDisplayedWhenStopped = false
        let warn = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 12, weight: .regular).applying(.init(paletteColors: [.white])))
        errorIcon = NSImageView(image: warn ?? NSImage()); errorIcon.setAccessibilityElement(false); errorIcon.cell?.setAccessibilityElement(false); errorIcon.isHidden = true
        note.font = .systemFont(ofSize: 13); note.textColor = .white; note.alignment = .center
        note.preferredMaxLayoutWidth = 420; note.isSelectable = false
        note.setAccessibilityIdentifier("note-text")
        noteRow = NSStackView(views: [spinner, errorIcon, note]); noteRow.orientation = .horizontal; noteRow.spacing = 6; noteRow.alignment = .centerY
        noteRow.setAccessibilityIdentifier("note-row")
        noteRow.translatesAutoresizingMaskIntoConstraints = false
        noteBox = NSView(); noteBox.wantsLayer = true; noteBox.layer?.cornerRadius = 10
        noteBox.addSubview(noteRow)
        NSLayoutConstraint.activate([
            noteRow.topAnchor.constraint(equalTo: noteBox.topAnchor, constant: 6), noteRow.bottomAnchor.constraint(equalTo: noteBox.bottomAnchor, constant: -6),
            noteRow.leadingAnchor.constraint(equalTo: noteBox.leadingAnchor, constant: 12), noteRow.trailingAnchor.constraint(equalTo: noteBox.trailingAnchor, constant: -12),
        ])

        whyLabel.alignment = .center; whyLabel.preferredMaxLayoutWidth = 420; whyLabel.isSelectable = false
        whyLabel.font = .systemFont(ofSize: 12); whyLabel.textColor = NSColor.white.withAlphaComponent(0.88); whyLabel.setAccessibilityIdentifier("why")
        reportButton.target = self; reportButton.action = #selector(reportClicked); reportButton.isBordered = false
        reportButton.attributedTitle = NSAttributedString(string: Strings.reportLink, attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.white.withAlphaComponent(0.92),
                                                                                              .underlineStyle: NSUnderlineStyle.single.rawValue])
        reportButton.setAccessibilityIdentifier("report-problem"); reportButton.isHidden = true
        noteArea = NSStackView(views: [noteBox, whyLabel, reportButton]); noteArea.orientation = .vertical; noteArea.alignment = .centerX; noteArea.spacing = 6
        noteArea.setAccessibilityIdentifier("note")

        let made = LinkButton(title: "Made by \(Brand.name)", url: BrandLinks.firstRunWebsite, id: "made", size: 11, quiet: true); made.quietColor = NSColor.white.withAlphaComponent(0.88)
        madeLink = made

        buildInstallingView()
        let stack = NSStackView()
        mainStack = stack
        stack.orientation = .vertical; stack.alignment = .centerX; stack.distribution = .gravityAreas; stack.spacing = 10
        for v in [iconView, titleLabel, lineLabel, primary, noteArea, tileRow, smallLabel, installingView] { stack.addView(v, in: .center) }
        stack.addView(made, in: .bottom)
        stack.setCustomSpacing(18, after: iconView); stack.setCustomSpacing(8, after: titleLabel); stack.setCustomSpacing(26, after: lineLabel)
        stack.setCustomSpacing(14, after: primary); stack.setCustomSpacing(18, after: noteArea)
        stack.setCustomSpacing(12, after: tileRow); stack.setCustomSpacing(12, after: smallLabel)
        stack.edgeInsets = NSEdgeInsets(top: 44, left: 40, bottom: 18, right: 40)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let w = AppWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 400), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = Strings.welcomeTitle           // stays for the Window menu and VoiceOver
        w.titleVisibility = .hidden              // the heading below says it
        w.titlebarAppearsTransparent = true
        w.isMovableByWindowBackground = true
        w.appearance = NSAppearance(named: .darkAqua)   // the background is always saturated purple: text, spinners and scrollers draw light on it
        w.initialFirstResponder = primary
        w.isReleasedWhenClosed = false
        w.delegate = self
        let content = WelcomeBackdropView()
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor), stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor), stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            content.widthAnchor.constraint(equalToConstant: 560),
        ])
        w.contentView = content
        w.setContentSize(NSSize(width: 560, height: max(400, stack.fittingSize.height)))
        return w
    }

    /// The window follows its content (never under 400 pt); the top edge stays where it was. The height change is animated unless Reduce Motion is on.
    private func fit() {
        guard let w = panel, let content = w.contentView else { return }
        content.layoutSubtreeIfNeeded()
        let old = w.frame
        let chrome = old.height - content.frame.height   // 0 with a full-size content view
        let height = max(400, mainStack.fittingSize.height) + chrome
        let f = NSRect(x: old.origin.x, y: old.maxY - height, width: 560, height: height)
        if abs(height - old.height) < 0.5 && old.width == 560 { return }
        w.setFrame(f, display: true, animate: w.isVisible && abs(height - old.height) >= 0.5 && !reduceMotionOn)
    }

    /// One tile: a 32 pt coloured rounded square with a symbol drawn by us (never a real logo), the tool's name and a one-line caption.
    /// `installed`: a green tick at its top-right corner. `dim`: not reached yet (half transparent).
    private func tileView(_ r: Requirement, installed: Bool, dim: Bool, caption: Bool = true) -> NSView {
        let square = NSView(); square.wantsLayer = true
        square.layer?.backgroundColor = r.tileColor.cgColor; square.layer?.cornerRadius = 8
        square.translatesAutoresizingMaskIntoConstraints = false
        square.widthAnchor.constraint(equalToConstant: 32).isActive = true
        square.heightAnchor.constraint(equalToConstant: 32).isActive = true
        let sym = NSImage(systemSymbolName: r.symbol, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 15, weight: .semibold).applying(.init(paletteColors: [.white])))
        let iv = NSImageView(image: sym ?? NSImage()); iv.translatesAutoresizingMaskIntoConstraints = false
        iv.setAccessibilityElement(false); iv.cell?.setAccessibilityElement(false)   // decorative: VoiceOver reads the name and caption below, not the symbol's name ("Box")
        square.addSubview(iv)
        NSLayoutConstraint.activate([iv.centerXAnchor.constraint(equalTo: square.centerXAnchor), iv.centerYAnchor.constraint(equalTo: square.centerYAnchor)])
        if installed {
            let tick = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 12, weight: .regular).applying(.init(paletteColors: [.white, .systemGreen])))
            let tv = NSImageView(image: tick ?? NSImage()); tv.translatesAutoresizingMaskIntoConstraints = false
            tv.setAccessibilityElement(false); tv.cell?.setAccessibilityElement(false)
            square.addSubview(tv)
            NSLayoutConstraint.activate([tv.centerXAnchor.constraint(equalTo: square.trailingAnchor, constant: -1), tv.centerYAnchor.constraint(equalTo: square.topAnchor, constant: 1)])
            square.layer?.masksToBounds = false
        }
        let name = label(r.name, size: 11, weight: .semibold, color: .white, wrap: true); name.preferredMaxLayoutWidth = 108; name.alignment = .center
        let cap = label(r.caption, size: 11, color: NSColor.white.withAlphaComponent(0.85), wrap: true); cap.preferredMaxLayoutWidth = 108; cap.alignment = .center
        name.heightAnchor.constraint(equalToConstant: 28).isActive = true   // room for two lines in every tile, so the row lines up
        cap.setContentCompressionResistancePriority(.required, for: .vertical)
        name.setContentCompressionResistancePriority(.required, for: .vertical)
        cap.isHidden = !caption
        let v = NSStackView(views: [square, name, cap]); v.orientation = .vertical; v.alignment = .centerX; v.spacing = 2
        v.setCustomSpacing(6, after: square)
        v.widthAnchor.constraint(equalToConstant: 112).isActive = true
        v.setAccessibilityLabel("\(r.name). \(r.caption)" + (installed ? ". Installed" : ""))
        v.alphaValue = dim ? 0.5 : 1
        return v
    }

    /// Shows the current stage: the strings come from `Strings.look` (one table, word-counted by the tests).
    /// The app icon that matches the app's light or dark look (the window itself is always drawn dark, so appIconImage would always pick the dark one).
    private func welcomeIcon() -> NSImage {
        let dark = Brand.isDark(NSApp.effectiveAppearance)
        guard let rep = Brand.bitmap(dark: dark, points: 72) else { return appIconImage(points: 72) }
        let img = NSImage(size: NSSize(width: 72, height: 72)); img.addRepresentation(rep); return img
    }

    private func render() {
        iconView.image = welcomeIcon()
        let missing = Requirements.missing()
        let items = (stage == .waiting || stage == .installing) ? installItems : missing
        let marker = (try? String(contentsOf: Requirements.stepMarker, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
        let look = Strings.look(stage, missing: items, step: waitingStepNote(marker: marker, items: items), appleStep: marker == "clt-window", failure: failureReason, returning: FirstRun.isDone,
                              prepNote: stage == .preparing ? prepNote : nil)
        if let w = panel, w.isVisible, let last = lastRenderedStage, last != stage, !reduceMotionOn {   // cross-fade between steps
            let t = CATransition(); t.type = .fade; t.duration = 0.22; t.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            w.contentView?.layer?.add(t, forKey: "stage-fade")
        }
        lastRenderedStage = stage
        titleLabel.stringValue = look.title ?? Strings.welcomeTitle
        installingView.isHidden = stage != .installing
        lineLabel.stringValue = look.line ?? ""
        // At most one small line: a spinner note, an error or the "window closed?" nudge (all under the button) takes the line's place.
        // The line keeps its space (invisible), so the button never moves between steps.
        let noteTakesLine = look.line != nil && (errorText != nil || look.busy || stage == .stillWaiting)
        lineLabel.isHidden = look.line == nil
        lineLabel.alphaValue = noteTakesLine ? 0 : 1; lineLabel.cell?.setAccessibilityElement(!noteTakesLine)   // the cell carries the text for VoiceOver
        let current = marker.flatMap { Requirement(rawValue: $0) }.flatMap { items.firstIndex(of: $0) }
        for v in tileRow.views { tileRow.removeView(v) }
        for (i, r) in look.tiles.enumerated() {
            let installed = stage == .waiting && !missing.contains(r)
            let reached = i <= (current ?? 0)
            let dim = stage == .waiting && !installed && !reached
            tileRow.addView(tileView(r, installed: installed, dim: dim, caption: look.tileCaptions), in: .center)
        }
        tileRow.isHidden = look.tiles.isEmpty
        smallLabel.stringValue = look.smallPrint ?? ""; smallLabel.isHidden = look.smallPrint == nil
        if let b = look.button { primary.title = (errorText != nil || stage == .installFailed) ? Strings.tryAgainButton : b; primary.isEnabled = look.buttonEnabled; primary.isHidden = false } else { primary.isHidden = true }
        note.stringValue = errorText ?? look.note ?? ""
        note.setAccessibilityLabel(errorText.map { "Error: " + $0 })   // VoiceOver says it is an error
        note.textColor = .white
        noteBox.layer?.backgroundColor = errorText != nil ? NSColor.white.withAlphaComponent(0.16).cgColor : nil
        errorIcon.isHidden = errorText == nil
        if look.busy && errorText == nil { spinner.startAnimation(nil) } else { spinner.stopAnimation(nil) }
        noteRow.isHidden = note.stringValue.isEmpty; noteBox.isHidden = noteRow.isHidden
        whyLabel.stringValue = look.why ?? ""; whyLabel.isHidden = look.why == nil
        reportButton.isHidden = !(errorText != nil || stage == .installFailed)   // every error row can be reported
        noteArea.isHidden = noteRow.isHidden && whyLabel.isHidden && reportButton.isHidden
        mainStack.setCustomSpacing(noteArea.isHidden ? 12 : 14, after: primary)
        if stage == .installing {
            renderInstalling(force: true)
            if paneTimer == nil { paneTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.renderInstalling() } }
        } else { paneTimer?.invalidate(); paneTimer = nil }
        fit()
        announce(look.line ?? look.title, note.stringValue)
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

    @objc private func reportClicked() { ReportFlow.problem(.error) }   // every error row opens the form with trigger error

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
        case .installing: break   // the pane's own timer keeps it current; the end comes from the runner
        case .signIn, .watching, .stillWaiting:
            if stage == .watching, Date().timeIntervalSince(watchStarted) > ConnectFlow.timeout {
                stage = .stillWaiting; errorText = nil; render(); (panel as? AppWindow)?.presentInFront(); return   // back from hiding: the nudge must be seen
            }
            if stage == .signIn, !Requirements.missing().isEmpty { stage = installStage(); render(); return }   // something was removed meanwhile
            ticks += 1
            if forcedSignIn, stage != .signIn, ticks % 5 == 0 { requestRead() }   // every 10 s: the same cookie does not tell, a working read does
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
        CalendarPrep.shared.start()   // usually running since Install was clicked; this starts it when it gave up or was never started
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self = self, self.stage == .flash else { return }
            self.stage = .signIn; self.render()
        }
    }

    private func signedIn() {
        ProblemReport.clearSetupFailure()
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
        case .install, .installFailed: installInWindow()
        case .waiting:
            let marker = (try? String(contentsOf: Requirements.stepMarker, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
            if marker == "clt", Requirements.showAppleInstaller() { break }
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app"))
        case .lowSpace: if let u = URL(string: Strings.storageURL) { NSWorkspace.shared.open(u) }
        case .signIn, .watching, .stillWaiting: signIn()
        case .done: panel?.close()
        default: break
        }
    }

    /// The test hook and isolated copies (see `Requirements.installRoute`): true when Install must not run the script.
    private func installStopped(terminal: Bool) -> Bool {
        switch Requirements.installRoute(fake: SetupStep.fake, isolated: Requirements.isolated, terminal: terminal) {
        case .fakeFailure(let step):
            SetupStepFailure.fake(step).record()
            failureReason = step.errorLine; stage = .installFailed; render(); return true
        case .refusedTerminal:
            logDetail("setup: an isolated copy (NEXTCAL_HOME) does not open the setup script in Terminal")
            fail(Strings.errorInstaller); return true
        case .window, .terminal: return false
        }
    }

    private func installInWindow() {
        if installStopped(terminal: false) { return }
        Requirements.clearMarkers()   // started, step and failed markers, before the script can create it again
        guard Requirements.writeInstaller() else { fail(Strings.errorInstaller); return }
        writePrivate(Data("1\n".utf8), to: FirstRun.installRequestedFlag)
        installItems = Requirements.missing(); failureReason = nil; switchToTerminal = false
        let runner = SetupRunner.shared
        runner.onExit = { [weak self] code, cancelled in self?.setupEnded(code: code, cancelled: cancelled) }
        do { try runner.start(script: Requirements.scriptToRun(), items: installItems) }
        catch { logDetail("setup: could not start the script: \(error.localizedDescription)"); fail(Strings.errorInstaller); return }
        paneRevision = -1; checklistSignature = ""
        stage = .installing; render()
        CalendarPrep.shared.start()   // the Calendar window is made while Firefox downloads (it waits for what it needs)
    }

    /// The script ended (finished, failed or stopped). With the window closed the next opening says what happened.
    private func setupEnded(code: Int32, cancelled: Bool) {
        let runner = SetupRunner.shared
        writePrivate(Data(runner.console.text.utf8), to: Config.dir.appendingPathComponent("Calendar Desk Setup.log"))
        if switchToTerminal { switchToTerminal = false; if panel != nil { installInTerminal() }; return }
        if Requirements.missing().isEmpty { if panel != nil, stage == .installing { requirementsInstalled() }; return }
        let reason = cancelled ? "stopped" : (runner.state.failure ?? Requirements.lastFailure())
        failureReason = reason; pendingFailure = panel == nil ? reason : nil
        guard panel != nil else { return }
        (panel as? AppWindow)?.presentInFront()
        stage = FreeSpace.isLow() ? .lowSpace : .installFailed; render()
    }

    private func installInTerminal() {
        if installStopped(terminal: true) { return }
        Requirements.clearMarkers()   // started, step and failed markers, before the script can create it again
        guard Requirements.writeAndOpenInstaller() else { fail(Strings.errorInstaller); return }
        writePrivate(Data("1\n".utf8), to: FirstRun.installRequestedFlag)
        installClicked = Date(); sawInstaller = false; failureReason = nil
        installItems = Requirements.missing()
        stage = .waiting; render()
        CalendarPrep.shared.start()
    }

    private func signIn() {
        if connectedNow() { signedIn(); return }
        stage = .preparing; prepNote = nil; render()
        let prep = CalendarPrep.shared
        prep.onProgress = { [weak self] in self?.showPrepProgress() }
        DispatchQueue.global(qos: .userInitiated).async {
            let st = prep.status
            let action = signInPrep(running: st.running, ready: !st.running && CalendarPrep.isReady(), failed: st.failed)
            DispatchQueue.main.async {
                guard self.stage == .preparing else { return }
                switch action {
                case .open: self.openSignInWindow()
                case .wait: prep.hurry(); self.showPrepProgress(); prep.whenDone { self.afterPrep(retried: false) }
                case .retry: self.prepNote = Strings.preparingAgain; self.render(); prep.start(); prep.hurry(); prep.whenDone { self.afterPrep(retried: true) }
                case .start: prep.start(); prep.hurry(); prep.whenDone { self.afterPrep(retried: false) }
                }
            }
        }
    }

    /// While Sign In waits for the background work: which part runs now (the note after a failure stays as it is).
    private func showPrepProgress() {
        guard stage == .preparing, prepNote != Strings.preparingAgain else { return }
        let st = CalendarPrep.shared.status
        let note = st.part.map { Strings.preparingStep($0.rawValue, of: CalendarPrep.parts) }
        if note != prepNote, st.running { prepNote = note; render() }
    }

    /// The background work ended while Sign In waited. A failure is tried once more the old way (the note says so), then reported.
    private func afterPrep(retried: Bool) {
        guard stage == .preparing else { return }
        if firefoxPWAPath() == nil || !Requirements.missing().isEmpty { stage = installStage(); render(); return }   // a tool was removed meanwhile
        let failed = CalendarPrep.shared.status.failed || calendarSite() == nil
        if failed, !retried {
            prepNote = Strings.preparingAgain; render()
            CalendarPrep.shared.start(); CalendarPrep.shared.hurry(); CalendarPrep.shared.whenDone { [weak self] in self?.afterPrep(retried: true) }
            return
        }
        if failed {
            logDetail("sign-in: could not set up the Calendar app (see the line before)")
            stage = .signIn; fail(Strings.setupError(CalendarPrep.shared.failedStep)); return
        }
        openSignInWindow()
    }

    /// Everything is made: open the Calendar window on Google's sign-in page.
    private func openSignInWindow() {
        ProblemReport.clearSetupFailure()
        onChanged()
        ConnectFlow.openSignIn()
        watchStarted = Date()
        stage = .watching; render()
        // Google's sign-in page is the only thing to look at now: this window steps out of its way (hidden, not closed). It comes
        // back by itself with "You're all set." after the sign-in, or with a nudge if the sign-in does not happen.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { if self.stage == .watching { NSApp.hide(nil) } }
    }
}

// MARK: - The installing stage
extension FirstRunWindow {
    fileprivate func buildInstallingView() {
        let soft = NSColor.white
        checklist = NSStackView(); checklist.orientation = .vertical; checklist.alignment = .leading; checklist.spacing = 5
        checklist.setAccessibilityIdentifier("checklist")
        bar = WelcomeProgressBar(); bar.translatesAutoresizingMaskIntoConstraints = false
        bar.widthAnchor.constraint(equalToConstant: 320).isActive = true; bar.heightAnchor.constraint(equalToConstant: 8).isActive = true
        percentLabel = NSTextField(labelWithString: "0 %"); percentLabel.isHidden = true   // the status line says the percent
        statusLabel = NSTextField(wrappingLabelWithString: ""); statusLabel.font = .systemFont(ofSize: 15); statusLabel.textColor = soft; statusLabel.alignment = .center
        statusLabel.isSelectable = false; statusLabel.preferredMaxLayoutWidth = 420; statusLabel.setAccessibilityIdentifier("status")
        appleButton = NSButton(title: Strings.showAppleButton, target: self, action: #selector(showAppleClicked))
        appleButton.bezelStyle = .rounded; appleButton.controlSize = .small; appleButton.isHidden = true
        // the status line sits straight in the vertical stack: a wrapping label inside a horizontal stack had no reliable height
        // the pane: read-only, monospaced, about 10 lines, on a dark veil over the purple
        paneText = TerminalPaneView(); paneText.isEditable = false; paneText.isSelectable = true; paneText.isRichText = false
        paneText.drawsBackground = false; paneText.textColor = NSColor.white.withAlphaComponent(0.88)
        paneText.font = .monospacedSystemFont(ofSize: 11, weight: .regular); paneText.textContainerInset = NSSize(width: 8, height: 8)
        paneText.isVerticallyResizable = true; paneText.isHorizontallyResizable = false; paneText.autoresizingMask = [.width]
        paneText.textContainer?.widthTracksTextView = true
        paneText.setAccessibilityLabel("Setup terminal")
        paneScroll = NSScrollView(); paneScroll.documentView = paneText; paneScroll.hasVerticalScroller = true
        paneScroll.drawsBackground = true; paneScroll.backgroundColor = NSColor.black.withAlphaComponent(0.32)   // the clip view draws the veil (a layer colour alone was drawn over)
        paneScroll.borderType = .noBorder; paneScroll.wantsLayer = true; paneScroll.layer?.cornerRadius = 10; paneScroll.layer?.masksToBounds = true
        paneScroll.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.35).cgColor
        paneScroll.translatesAutoresizingMaskIntoConstraints = false; paneScroll.setAccessibilityIdentifier("details")
        paneScroll.heightAnchor.constraint(equalToConstant: 150).isActive = true
        cancelButton = NSButton(title: Strings.cancelButton, target: self, action: #selector(cancelClicked))
        // three quiet links in one row; Tab reaches each of them and shows the focus ring
        for (b, sel, id) in [(detailsToggle, #selector(toggleDetails), "details-toggle"), (terminalLink, #selector(openInTerminalClicked), "terminal-link"), (cancelButton, #selector(cancelClicked), "cancel")] {
            b.target = self; b.action = sel; b.isBordered = false; b.setAccessibilityIdentifier(id)
        }
        detailsToggle.title = detailsShown ? Strings.hideDetails : Strings.showDetails; styleLinks()
        let left = NSView(), right = NSView()
        let bottom = NSStackView(views: [left, detailsToggle, terminalLink, cancelButton, right]); bottom.orientation = .horizontal; bottom.spacing = 14; bottom.alignment = .centerY
        left.widthAnchor.constraint(equalTo: right.widthAnchor).isActive = true
        installingView = NSStackView(views: [statusLabel, appleButton, bar, checklist, paneScroll, bottom])
        installingView.orientation = .vertical; installingView.alignment = .centerX; installingView.spacing = 16
        installingView.setCustomSpacing(18, after: bar); installingView.setCustomSpacing(18, after: checklist); installingView.setAccessibilityIdentifier("installing")
        installingView.isHidden = true
        for v in [paneScroll, bottom] { v.translatesAutoresizingMaskIntoConstraints = false; v.widthAnchor.constraint(equalToConstant: 464).isActive = true }
    }

    fileprivate func styleLinks() {
        for b in [detailsToggle, terminalLink, cancelButton] {
            b.attributedTitle = NSAttributedString(string: b.title, attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.white.withAlphaComponent(0.92),
                                                                              .underlineStyle: NSUnderlineStyle.single.rawValue])
        }
    }

    private func checklistRow(_ r: Requirement, _ state: SetupState.ItemState) -> NSView {
        let mark: NSView
        switch state {
        case .working:
            let sp = NSProgressIndicator(); sp.style = .spinning; sp.controlSize = .small; sp.startAnimation(nil); mark = sp
        default:
            let name = state == .done ? "checkmark.circle.fill" : (state == .failed ? "xmark.circle.fill" : "circle")
            let color: NSColor = state == .waiting ? NSColor.white.withAlphaComponent(0.4) : .white
            let img = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 14, weight: .regular).applying(.init(paletteColors: [color])))
            mark = NSImageView(image: img ?? NSImage())
        }
        mark.translatesAutoresizingMaskIntoConstraints = false
        mark.setAccessibilityElement(false); (mark as? NSImageView)?.cell?.setAccessibilityElement(false)   // the row says "Homebrew, done"
        mark.widthAnchor.constraint(equalToConstant: 16).isActive = true; mark.heightAnchor.constraint(equalToConstant: 16).isActive = true
        let t = NSTextField(labelWithString: r.name); t.font = .systemFont(ofSize: 13, weight: state == .working ? .semibold : .regular)
        t.textColor = state == .waiting ? NSColor.white.withAlphaComponent(0.6) : .white
        let row = NSStackView(views: [mark, t]); row.orientation = .horizontal; row.spacing = 8; row.alignment = .centerY
        let words = [SetupState.ItemState.waiting: "waiting", .working: "working", .done: "done", .failed: "failed"][state] ?? ""
        row.setAccessibilityLabel("\(r.name), \(words)")
        return row
    }

    /// Brings the checklist, the bar, the status line and the pane up to date. Cheap when nothing changed (it runs 4 times a second).
    fileprivate func renderInstalling(force: Bool = false) {
        guard stage == .installing else { return }
        let runner = SetupRunner.shared, st = runner.state
        var changedLayout = force
        let signature = st.items.map { "\($0.rawValue)=\(st.state(of: $0).rawValue)" }.joined(separator: ",")
        if signature != checklistSignature {
            checklistSignature = signature
            checklist.arrangedSubviews.forEach { checklist.removeArrangedSubview($0); $0.removeFromSuperview() }
            for r in st.items { checklist.addArrangedSubview(checklistRow(r, st.state(of: r))) }
            changedLayout = true
        }
        if checklist.isHidden != (st.items.count <= 1) { checklist.isHidden = st.items.count <= 1; changedLayout = true }
        let overall = st.overallPercent
        bar.doubleValue = Double(overall); percentLabel.stringValue = "\(overall) %"
        let appleOpen = st.current == .clt && Requirements.appleInstallerApp() != nil
        let wantsPassword = runner.wantsHiddenLine
        let status = wantsPassword ? Strings.passwordHint : st.waitingForAdmin ? Strings.adminHint : Strings.installStatus(item: st.current, percent: st.current.flatMap { st.percents[$0] }, appleWindow: appleOpen)
        if status != statusLabel.stringValue { statusLabel.stringValue = status; announce(status, ""); changedLayout = true }
        if appleButton.isHidden == appleOpen { appleButton.isHidden = !appleOpen }
        if askedPassword != wantsPassword {   // macOS's own prompt waits in the terminal: show it, put the typing there, outline it
            askedPassword = wantsPassword
            if wantsPassword {
                if !detailsShown { toggleDetails() }
                panel?.makeFirstResponder(paneText)
            }
            paneScroll.layer?.borderWidth = wantsPassword ? 2 : 0
            paneScroll.layer?.borderColor = NSColor.white.withAlphaComponent(0.8).cgColor
        }
        if paneScroll.isHidden == detailsShown { paneScroll.isHidden = !detailsShown; changedLayout = true }
        if paneRevision != runner.console.revision {
            paneRevision = runner.console.revision
            let clip = paneScroll.contentView, atEnd = paneText.frame.height - clip.bounds.maxY < 24
            paneText.string = runner.console.text
            if atEnd { paneText.scrollToEndOfDocument(nil) }
        }
        if changedLayout { fit() }
    }

    @objc fileprivate func toggleDetails() {
        detailsShown.toggle()
        detailsToggle.title = detailsShown ? Strings.hideDetails : Strings.showDetails; styleLinks()
        renderInstalling(force: true)
    }
    @objc fileprivate func showAppleClicked() { _ = Requirements.showAppleInstaller() }
    @objc fileprivate func openInTerminalClicked() {
        if SetupRunner.shared.running { switchToTerminal = true; SetupRunner.shared.cancel() } else { installInTerminal() }
    }
    @objc fileprivate func cancelClicked() {
        guard SetupRunner.shared.running, let w = panel else { return }
        let alert = NSAlert()
        alert.messageText = Strings.stopQuestion; alert.informativeText = Strings.stopInfo
        alert.addButton(withTitle: Strings.stopButton); alert.addButton(withTitle: Strings.keepButton)
        alert.beginSheetModal(for: w) { resp in if resp == .alertFirstButtonReturn { SetupRunner.shared.cancel() } }
    }
}
