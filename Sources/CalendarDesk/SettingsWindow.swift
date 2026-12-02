import Cocoa

// MARK: - Small AppKit helpers shared by the Settings and Welcome windows

/// Brings the app to the front. Calendar Desk is an accessory app (menu bar only, no Dock icon, no main menu): macOS 14 and later
/// ignores `activate(ignoringOtherApps:)`, so the cooperative `activate()` is used there.
func activateApp() {
    if #available(macOS 14.0, *) { NSApp.activate() } else { NSApp.activate(ignoringOtherApps: true) }
}

/// A window that takes keyboard focus at once and closes with ⌘W and Escape: the app has no main menu that would do it.
final class AppWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, event.charactersIgnoringModifiers == "w" {
            performClose(nil); return true
        }
        return super.performKeyEquivalent(with: event)
    }
    override func cancelOperation(_ sender: Any?) { performClose(sender) }
    /// Shows the window in front, active and key, so the first click is not lost on an inactive window.
    func presentInFront() {
        activateApp()
        makeKeyAndOrderFront(nil)
        orderFrontRegardless()
    }
}

/// A moment after a window has closed, hand freed heap pages back to the system (the resident size stays lower).
func scheduleMemoryRelief() {
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { _ = malloc_zone_pressure_relief(nil, 0) }
}

/// A text button that looks like a link and opens `url` (through `openExternal`, so tests can record it).
/// `quiet`: secondary colour, underlined only while the pointer is over it (the Welcome window).
final class LinkButton: NSButton {
    private var url: URL?
    private var quiet = false
    private var linkSize: CGFloat = 13
    private var tracking: NSTrackingArea?
    convenience init(title: String, url: URL, id: String, size: CGFloat = 13, quiet: Bool = false) {
        self.init(frame: .zero)
        self.url = url
        self.quiet = quiet
        self.linkSize = size
        self.title = title
        self.isBordered = false
        self.focusRingType = .none          // a window must never open with a highlighted link
        self.refusesFirstResponder = true
        self.setButtonType(.momentaryChange)
        showTitle(underlined: !quiet)
        self.target = self
        self.action = #selector(go)
        self.toolTip = linkTooltip(url)
        self.setAccessibilityIdentifier(id)
        self.setAccessibilityLabel(title)
    }
    private func showTitle(underlined: Bool) {
        var attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: linkSize), .foregroundColor: quiet ? NSColor.secondaryLabelColor : NSColor.linkColor]
        if underlined { attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        attributedTitle = NSAttributedString(string: title, attributes: attrs)
    }
    @objc private func go() { if let u = url { openExternal(u) } }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t); tracking = nil }
        guard quiet else { return }
        let t = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(t); tracking = t
    }
    override func mouseEntered(with event: NSEvent) { if quiet { showTitle(underlined: true) } }
    override func mouseExited(with event: NSEvent) { if quiet { showTitle(underlined: false) } }
}

/// The main button of the Welcome window. It draws its own accent-coloured bezel, so it is filled whether or not the window is key
/// (a system push button turns white in an inactive window).
final class AccentButton: NSButton {
    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 32) }
    override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsets() }   // the frame is the drawn button: 260 wide means 260 wide
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 7, yRadius: 7)
        (isEnabled ? NSColor.controlAccentColor.withAlphaComponent(isHighlighted ? 0.85 : 1) : NSColor.disabledControlTextColor.withAlphaComponent(0.3)).setFill()
        path.fill()
        let para = NSMutableParagraphStyle(); para.alignment = .center
        let text = NSAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: NSColor.white, .paragraphStyle: para])
        let h = text.size().height
        text.draw(in: NSRect(x: 8, y: (bounds.height - h) / 2, width: bounds.width - 16, height: h))
    }
    override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7).fill() }
    override var focusRingMaskBounds: NSRect { bounds }
}

func label(_ text: String, size: CGFloat = 13, weight: NSFont.Weight = .regular, color: NSColor = .labelColor, wrap: Bool = false) -> NSTextField {
    let l = wrap ? NSTextField(wrappingLabelWithString: text) : NSTextField(labelWithString: text)
    l.font = .systemFont(ofSize: size, weight: weight)
    l.textColor = color
    l.alignment = .center
    l.isSelectable = false
    return l
}

/// The icon the windows show, as one small bitmap (twice the point size, for sharp text on Retina): the .icns holds sizes
/// up to 1024 px and a window that stays open should not keep those in memory.
func appIconImage(points: CGFloat = 96) -> NSImage {
    var source: NSImage?
    if Bundle.main.bundleIdentifier != nil, Bundle.main.path(forResource: "AppIcon", ofType: "icns") != nil { source = NSApp.applicationIconImage }
    else {   // a development build: look for assets/AppIcon.icns above the executable
        var dir = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL.deletingLastPathComponent()
        for _ in 0..<5 where source == nil {
            source = NSImage(contentsOf: dir.appendingPathComponent("assets/AppIcon.icns"))
            dir.deleteLastPathComponent()
        }
    }
    guard let src = source else { return NSApp.applicationIconImage }
    let px = Int(points * 2)
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                     isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return src }
    rep.size = NSSize(width: points, height: points)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    src.draw(in: NSRect(x: 0, y: 0, width: points, height: points), from: .zero, operation: .copy, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    let img = NSImage(size: rep.size); img.addRepresentation(rep)
    return img
}

/// "Version 0.2.0" from the bundle, "dev build" when the program does not run from an app bundle.
func versionLine() -> String {
    guard let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String else { return "dev build" }
    return "Version \(v)"
}
/// The build number (commit count), for the tooltip of the version line and for bug reports.
func buildNumber() -> String? { Bundle.main.infoDictionary?["CFBundleVersion"] as? String }


/// Clipping check (tests): every visible text field whose text needs more height than its box has. Returns one line per field.
func clippingLines(in root: NSView, prefix: String) -> [String] {
    root.layoutSubtreeIfNeeded()
    var out: [String] = []
    func walk(_ v: NSView) {
        if v.isHidden { return }
        if let t = v as? NSTextField, !t.stringValue.isEmpty, let cell = t.cell {
            let need = ceil(cell.cellSize(forBounds: NSRect(x: 0, y: 0, width: t.frame.width, height: 10000)).height)
            let box = t.frame.height
            let name = t.stringValue.count > 28 ? String(t.stringValue.prefix(27)) + "…" : t.stringValue
            out.append("\(prefix) \"\(name)\": needs \(Int(need)) pt, box \(Int(box.rounded())) pt" + (need > box.rounded() ? "  CLIPPED" : ""))
        }
        v.subviews.forEach(walk)
    }
    walk(root)
    return out
}

// MARK: - Settings & More
// ONE page, no tabs: the settings, who made the app (the cross-sell) and the way out. Every link comes from `BrandLinks`
// (see Links+Brand.swift); every visible string comes from `SettingsText` (word-counted by the tests).

final class SettingsWindow: NSObject, NSWindowDelegate {
    static let shared = SettingsWindow()
    /// Called after a setting changed that the menu bar must pick up (live updates, a new address).
    var onChanged: () -> Void = {}

    private var window: NSWindow?
    private var targets: [LinkTarget] = []
    private var loginBox = NSButton(checkboxWithTitle: SettingsText.openAtLoginToggle, target: nil, action: nil)
    private var liveBox = NSButton(checkboxWithTitle: SettingsText.liveToggle, target: nil, action: nil)
    private var addressButton: NSButton?
    private var result = NSTextField(wrappingLabelWithString: "")
    private var approvalRow = NSStackView()   // "macOS needs your OK…" and the Open Login Items button; shown only while approval is needed

    static func show() { shared.show() }

    /// Tests (`--clipping`): builds the page and measures every text with each possible result line.
    func clippingReport() -> [String] {
        let w = build(); var out: [String] = []
        for (i, text) in ([""] + SettingsText.resultStrings()).enumerated() {
            result.stringValue = text; result.isHidden = text.isEmpty
            guard let stack = w.contentView?.subviews.first else { continue }
            w.setContentSize(NSSize(width: 460, height: stack.fittingSize.height))
            out += clippingLines(in: w.contentView!, prefix: "settings[result \(i)]")
        }
        return out
    }

    private func show() {
        if window == nil { window = build() }
        loginBox.state = LoginItem.isEnabled ? .on : .off   // off unless the user switched it on; never "mixed"
        approvalRow.isHidden = !LoginItem.needsApproval
        liveBox.state = LiveSetting.isOn ? .on : .off
        result.stringValue = ""; result.isHidden = true
        say("")   // the window fits what is shown (the approval note may be there)
        window?.center()
        (window as? AppWindow)?.presentInFront()
        window?.makeFirstResponder(nil)   // nothing highlighted on opening
    }

    /// Closed windows are dropped (with their views and images); the next opening builds a fresh one.
    func windowWillClose(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in if self?.window?.isVisible == false { self?.window?.delegate = nil; self?.window = nil; self?.targets = [] } }   // after the window has finished closing
        scheduleMemoryRelief()
    }

    private func pill(_ title: String, _ id: String, target: AnyObject, action: Selector) -> NSButton {
        let b = NSButton(title: title, target: target, action: action)
        b.bezelStyle = .rounded; b.setAccessibilityIdentifier(id)
        return b
    }
    private func linkPill(_ title: String, _ url: URL, _ id: String) -> NSButton {
        let h = LinkTarget(url: url)
        targets.append(h)   // a button does not retain its target
        let b = pill(title, id, target: h, action: #selector(LinkTarget.go))
        b.toolTip = linkTooltip(url)
        return b
    }
    private func heading(_ text: String) -> NSTextField {
        let l = label(text, size: 13, weight: .semibold); l.alignment = .left; return l
    }
    private func rule() -> NSBox { let b = NSBox(); b.boxType = .separator; return b }

    private func build() -> NSWindow {
        // Header: icon, name, version and licence
        let icon = NSImageView(image: appIconImage(points: 64)); icon.imageScaling = .scaleProportionallyUpOrDown
        icon.widthAnchor.constraint(equalToConstant: 64).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 64).isActive = true
        icon.setAccessibilityLabel("Calendar Desk icon")
        let name = label(SettingsText.name, size: 20, weight: .bold); name.alignment = .left
        let version = label(SettingsText.versionLine(versionLine()), size: 12, color: .secondaryLabelColor); version.alignment = .left
        version.toolTip = buildNumber().map { "Build \($0)" }
        let whatsNew = LinkButton(title: SettingsText.whatsNew, url: BrandLinks.settingsWhatsNew, id: "whats-new", size: 12)
        let versionRow = NSStackView(views: [version, whatsNew]); versionRow.orientation = .horizontal; versionRow.spacing = 8; versionRow.alignment = .firstBaseline
        let titles = NSStackView(views: [name, versionRow]); titles.orientation = .vertical; titles.alignment = .leading; titles.spacing = 2
        let header = NSStackView(views: [icon, titles]); header.orientation = .horizontal; header.spacing = 14; header.alignment = .centerY
        header.edgeInsets = NSEdgeInsets(top: 0, left: -5, bottom: 0, right: 0)   // the icon art sits 5 pt off the text edge

        // Settings
        loginBox.target = self; loginBox.action = #selector(loginToggled); loginBox.setAccessibilityIdentifier("open-at-login")
        liveBox.target = self; liveBox.action = #selector(liveToggled); liveBox.setAccessibilityIdentifier("live-updates")
        let help = label(SettingsText.liveHelp, size: 11, color: .secondaryLabelColor, wrap: true); help.alignment = .left
        help.preferredMaxLayoutWidth = 340
        let helpRow = NSStackView(views: [help]); helpRow.edgeInsets = NSEdgeInsets(top: 0, left: 20, bottom: 0, right: 0)   // under the toggle label
        let address = pill(SettingsText.addressButton, "use-address", target: self, action: #selector(useAddress))
        addressButton = address
        let setup = pill(SettingsText.setupButton, "setup-google", target: self, action: #selector(setupGoogle))
        let actions = NSStackView(views: [address, setup]); actions.orientation = .horizontal; actions.spacing = 8
        result.font = .systemFont(ofSize: 12); result.textColor = .secondaryLabelColor; result.alignment = .left
        result.preferredMaxLayoutWidth = 380; result.isSelectable = false; result.isHidden = true
        result.setAccessibilityIdentifier("result")
        let approvalNote = label(LoginItem.approvalText(), size: 11, color: .secondaryLabelColor, wrap: true); approvalNote.alignment = .left
        approvalNote.preferredMaxLayoutWidth = 340
        approvalNote.setAccessibilityIdentifier("login-approval-note")
        let approvalButton = pill(LoginItem.approvalButton, "open-login-items", target: self, action: #selector(openLoginItems))
        approvalButton.controlSize = .small; approvalButton.font = .systemFont(ofSize: 11)
        approvalRow = NSStackView(views: [approvalNote, approvalButton]); approvalRow.orientation = .vertical; approvalRow.alignment = .leading; approvalRow.spacing = 6
        approvalRow.edgeInsets = NSEdgeInsets(top: 0, left: 20, bottom: 0, right: 0); approvalRow.isHidden = true
        let settings = NSStackView(views: [heading(SettingsText.settingsHeading), loginBox, approvalRow, liveBox, helpRow, actions, result])
        settings.orientation = .vertical; settings.alignment = .leading; settings.spacing = 8
        settings.setCustomSpacing(2, after: liveBox); settings.setCustomSpacing(12, after: helpRow)

        // Made by Manly Beach Labs
        let more = label(SettingsText.moreTools, size: 12, color: .secondaryLabelColor); more.alignment = .left
        let urls = [BrandLinks.settingsWebsite, BrandLinks.settingsX, BrandLinks.settingsGitHub, BrandLinks.settingsAILimiter]
        let ids = ["brand-website", "brand-x", "brand-github", "brand-ai-limiter"]
        let links = NSStackView(views: zip(zip(SettingsText.buttons, urls), ids).map { linkPill($0.0.0, $0.0.1, $0.1) })
        links.orientation = .horizontal; links.spacing = 8
        let made = NSStackView(views: [heading(SettingsText.madeHeading), more, links]); made.orientation = .vertical; made.alignment = .leading; made.spacing = 8

        // Footer
        let fine = label(SettingsText.notAffiliated, size: 11, color: .secondaryLabelColor); fine.alignment = .left
        let un = NSButton(title: "", target: self, action: #selector(uninstall))
        un.isBordered = false; un.setButtonType(.momentaryChange)
        un.attributedTitle = NSAttributedString(string: SettingsText.uninstallButton, attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])
        un.setAccessibilityIdentifier("uninstall")
        let spacer = NSView(); spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let footer = NSStackView(views: [fine, spacer, un]); footer.orientation = .horizontal; footer.alignment = .centerY

        let stack = NSStackView(views: [header, rule(), settings, rule(), made, rule(), footer])
        stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 14
        stack.edgeInsets = NSEdgeInsets(top: 24, left: 28, bottom: 16, right: 28)
        stack.translatesAutoresizingMaskIntoConstraints = false
        for v in stack.arrangedSubviews where v is NSBox || v === footer { v.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -56).isActive = true }

        let w = AppWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 400), styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        w.title = "Settings & More"
        w.isReleasedWhenClosed = false
        w.delegate = self
        let content = NSView()
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor), stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor), stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            content.widthAnchor.constraint(equalToConstant: 460),
        ])
        w.contentView = content
        w.setContentSize(NSSize(width: 460, height: stack.fittingSize.height))
        return w
    }

    private func say(_ text: String) {
        result.stringValue = text; result.isHidden = text.isEmpty
        guard let w = window, let stack = w.contentView?.subviews.first else { return }
        w.contentView?.layoutSubtreeIfNeeded()
        let old = w.frame
        w.setContentSize(NSSize(width: 460, height: stack.fittingSize.height))
        var f = w.frame; f.origin.x = old.origin.x; f.origin.y = old.maxY - f.height
        w.setFrame(f, display: true, animate: false)
    }

    // MARK: Actions

    @objc private func loginToggled() {
        let want = loginBox.state == .on
        if let problem = LoginItem.set(want), want {
            say(problem)
            loginBox.state = .off
        } else {
            if want && LoginItem.needsApproval { loginBox.state = .off }   // waits for the user's OK in System Settings: off, with the note
            say("")
        }
        approvalRow.isHidden = !LoginItem.needsApproval
        say(result.stringValue)   // fit the window to what is shown
    }
    @objc private func openLoginItems() { LoginItem.openApprovalPane() }

    @objc private func liveToggled() {
        LiveSetting.set(liveBox.state == .on)
        onChanged()   // the menu bar asks again (or stops asking Google) right away
    }

    /// The private address (secret iCal address) from the clipboard: checked, saved only if it works.
    @objc private func useAddress() {
        let s = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard isAcceptableICSAddress(s) else { say(SettingsText.addressEmpty); return }
        say(SettingsText.addressChecking)
        addressButton?.isEnabled = false   // one check at a time
        connectAddress(s) { [weak self] r in
            self?.addressButton?.isEnabled = true
            switch r {
            case .success(let n): self?.say(SettingsText.addressConnected(n)); self?.onChanged()
            case .failure: self?.say(SettingsText.addressFailed)
            }
        }
    }

    @objc private func setupGoogle() { FirstRunWindow.show() }
    @objc private func uninstall() { Uninstaller.confirmAndRun() }
}

/// Target of a button: opens one URL.
final class LinkTarget: NSObject {
    let url: URL
    init(url: URL) { self.url = url }
    @objc func go() { openExternal(url) }
}
