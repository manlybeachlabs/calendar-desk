import Cocoa

// The "Calendars and Accounts" section of Settings & More (REQ-ACC-03, REQ-ACC-10). The look follows
// `SettingsPreview.calendars()` (ReminderPreview.swift), the approved design.

enum CalendarsText {
    static let heading = "Calendars and Accounts"
    static let signedIn = "Signed in"
    static let note = "A ticked calendar shows in the menu bar and reminds."
    static let addButton = "Add Google Account…"
    /// Own budget, apart from the page's 70 words: calendar names and addresses (the person's data) are not counted.
    static let budget = 25
    static func visibleStrings() -> [String] { [heading, signedIn, note, addButton] }
    static let addAccountURL = URL(string: "https://accounts.google.com/AddSession?continue=https://calendar.google.com/calendar/")!
}

private final class TickBox: NSButton {
    var account = "", calendarID = ""
}

private final class DotView: NSView {
    var color: NSColor = .secondaryLabelColor
    override var intrinsicContentSize: NSSize { NSSize(width: 8, height: 8) }
    override func draw(_ dirtyRect: NSRect) { color.setFill(); NSBezierPath(ovalIn: bounds).fill() }
}

final class CalendarsSection: NSObject {
    static let shared = CalendarsSection()
    static let maxScrollHeight: CGFloat = 320    // REQ-ACC-03
    static let foldAbove = 8                     // an account with more calendars starts folded

    /// Called after a tick changed: the app filters its loaded events again at once and asks for a read after a tick on.
    var onTick: (Bool) -> Void = { _ in }
    /// Settings opened or regained focus: the app reads the lists now (through the gate and the live guard).
    var onListWanted: () -> Void = {}

    let block = NSStackView()          // heading, note, the list, the button
    let rule = NSBox()
    private let scroll = NSScrollView()
    private var heightConstraint: NSLayoutConstraint?
    private var folded: [String: Bool] = [:]
    private var lastAsk: Date?

    override init() {
        super.init()
        rule.boxType = .separator
        let head = label(CalendarsText.heading, size: 13, weight: .semibold); head.alignment = .left
        let note = label(CalendarsText.note, size: 11, color: .secondaryLabelColor, wrap: true); note.alignment = .left
        note.preferredMaxLayoutWidth = 404
        scroll.drawsBackground = false; scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true; scroll.borderType = .noBorder
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.widthAnchor.constraint(equalToConstant: 404).isActive = true
        let hc = scroll.heightAnchor.constraint(equalToConstant: 60); hc.isActive = true; heightConstraint = hc
        let add = NSButton(title: CalendarsText.addButton, target: self, action: #selector(addAccountClicked)); add.bezelStyle = .rounded
        add.setAccessibilityIdentifier("add-google-account")
        for v in [head, note, scroll, add] { block.addArrangedSubview(v) }
        block.orientation = .vertical; block.alignment = .leading; block.spacing = 8
        block.setCustomSpacing(10, after: scroll)
        reload()
    }

    /// REQ-ACC-10: Google's own sign-in, in the Calendar window. Nothing is stored by Calendar Desk.
    static func addAccount() { openInCalendarApp(CalendarsText.addAccountURL) }
    @objc private func addAccountClicked() { CalendarsSection.addAccount() }

    /// Asks the app for a read of the lists, at most once a minute (Settings opens or regains focus, REQ-ACC-02).
    func askListRead() {
        if let l = lastAsk, Date().timeIntervalSince(l) < 60 { return }
        lastAsk = Date()
        CalendarRegistry.shared.askListRead()
        onListWanted()
    }

    /// Builds the account blocks again from what the app knows. The whole section is hidden without any account (not signed in).
    func reload() {
        let accounts = CalendarRegistry.shared.accounts.filter { !$0.address.isEmpty }
        block.isHidden = accounts.isEmpty; rule.isHidden = accounts.isEmpty
        let doc = NSStackView(); doc.orientation = .vertical; doc.alignment = .leading; doc.spacing = 10
        doc.translatesAutoresizingMaskIntoConstraints = false
        for a in accounts { doc.addArrangedSubview(accountView(a)) }
        scroll.documentView = doc
        let clip = scroll.contentView
        NSLayoutConstraint.activate([doc.topAnchor.constraint(equalTo: clip.topAnchor), doc.leadingAnchor.constraint(equalTo: clip.leadingAnchor),
                                     doc.trailingAnchor.constraint(equalTo: clip.trailingAnchor)])
        doc.layoutSubtreeIfNeeded()
        heightConstraint?.constant = min(max(doc.fittingSize.height, 20), CalendarsSection.maxScrollHeight)
    }

    private func accountView(_ a: AccountInfo) -> NSView {
        let name = label(a.address, size: 12, weight: .medium); name.alignment = .left
        name.lineBreakMode = .byTruncatingTail
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let tag = label(CalendarsText.signedIn, size: 11, color: .secondaryLabelColor)
        let icon = NSImageView(image: NSImage(systemSymbolName: "person.crop.circle", accessibilityDescription: nil) ?? NSImage())
        var head: [NSView] = [icon, name, tag]
        let isFolded = folded[a.address] ?? (a.calendars.count > CalendarsSection.foldAbove)
        if a.calendars.count > CalendarsSection.foldAbove {   // a long list starts folded
            let d = NSButton(); d.setButtonType(.pushOnPushOff); d.bezelStyle = .disclosure; d.title = ""
            d.state = isFolded ? .off : .on
            d.target = self; d.action = #selector(foldClicked(_:)); d.identifier = NSUserInterfaceItemIdentifier(a.address)
            d.setAccessibilityLabel("Show the calendars of \(a.address)")
            head.insert(d, at: 0)
        }
        let top = NSStackView(views: head); top.orientation = .horizontal; top.spacing = 6; top.alignment = .centerY
        var views: [NSView] = [top]
        if !isFolded {
            for c in a.calendars {
                let box = TickBox(checkboxWithTitle: "", target: self, action: #selector(ticked(_:)))
                box.account = a.address; box.calendarID = c.id
                box.state = CalendarChoices.shared.isTicked(a.address, c.id) ? .on : .off
                box.setAccessibilityLabel(c.name)
                let dot = DotView()
                if let rgb = colorFromHex(c.color) { dot.color = NSColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1) }
                dot.translatesAutoresizingMaskIntoConstraints = false
                dot.widthAnchor.constraint(equalToConstant: 8).isActive = true
                dot.heightAnchor.constraint(equalToConstant: 8).isActive = true
                let t = label(c.name, size: 13); t.alignment = .left; t.lineBreakMode = .byTruncatingTail
                let row = NSStackView(views: [box, dot, t]); row.orientation = .horizontal; row.spacing = 4; row.alignment = .centerY
                row.edgeInsets = NSEdgeInsets(top: 0, left: 22, bottom: 0, right: 0)
                views.append(row)
            }
        }
        let s = NSStackView(views: views); s.orientation = .vertical; s.alignment = .leading; s.spacing = 4
        return s
    }

    @objc private func ticked(_ sender: TickBox) {
        let on = sender.state == .on
        CalendarChoices.shared.setTicked(sender.account, sender.calendarID, on)
        onTick(on)
    }

    @objc private func foldClicked(_ sender: NSButton) {
        folded[sender.identifier?.rawValue ?? ""] = sender.state == .off
        reload()
        SettingsWindow.shared.calendarsChanged(reloadList: false)
    }

    /// Every visible text of the section (calendar names and addresses are the person's own and not counted): tests.
    static func textLines() -> [String] {
        let accounts = CalendarRegistry.shared.accounts.filter { !$0.address.isEmpty }
        guard !accounts.isEmpty else { return [] }
        var out = CalendarsText.visibleStrings()
        for a in accounts {
            out.append("account: \(a.address) (not counted)")
            for c in a.calendars { out.append("  \(CalendarChoices.shared.isTicked(a.address, c.id) ? "[x]" : "[ ]") \(c.name) (not counted)") }
        }
        return out
    }
}
