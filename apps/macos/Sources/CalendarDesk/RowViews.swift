import Cocoa

/// Label that lets mouse events fall through to the row underneath.
final class PassthroughLabel: NSTextField {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// "Join" pill: its own view so it has its own hover state and click target, separate from the event row.
final class JoinPill: NSView {
    var onClick: () -> Void = {}
    private var hovering = false { didSet { needsDisplay = true } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override func draw(_ dirtyRect: NSRect) {
        let ink = NSColor.labelColor.withAlphaComponent(0.78)
        NSColor.labelColor.withAlphaComponent(hovering ? 0.16 : 0.07).setFill()   // quiet neutral pill, a bit darker on hover
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        shape.fill()
        if NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast {   // Increase Contrast: an outline instead of a faint fill
            NSColor.labelColor.withAlphaComponent(0.6).setStroke(); shape.lineWidth = 1; shape.stroke()
        }
        let text = NSAttributedString(string: "Join", attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .medium), .foregroundColor: ink])
        let icon = NSImage(systemSymbolName: "video.fill", accessibilityDescription: "Join call")?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 10, weight: .semibold).applying(.init(paletteColors: [ink])))
        let iconW: CGFloat = icon?.size.width ?? 0
        let tw = text.size().width, gap: CGFloat = icon == nil ? 0 : 4
        var x = (bounds.width - (iconW + gap + tw)) / 2
        if let icon = icon {
            icon.draw(in: NSRect(x: x, y: (bounds.height - icon.size.height) / 2, width: iconW, height: icon.size.height))
            x += iconW + gap
        }
        text.draw(at: NSPoint(x: x, y: (bounds.height - text.size().height) / 2))
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func mouseUp(with event: NSEvent) { enclosingMenuItem?.menu?.cancelTracking(); onClick() }
    /// VoiceOver: the same as a click.
    override func accessibilityPerformPress() -> Bool { enclosingMenuItem?.menu?.cancelTracking(); onClick(); return true }
}

/// The "Updated …" line: quiet, readable text in a row of its own (an enabled item, so VoiceOver reads it).
final class StatusRowView: NSView {
    init(text: String, inset: CGFloat = 14) {
        super.init(frame: NSRect(x: 0, y: 0, width: 400, height: 22))
        autoresizingMask = [.width]
        let l = PassthroughLabel(labelWithString: text)
        l.font = NSFont.menuFont(ofSize: 12)
        l.textColor = .secondaryLabelColor
        l.lineBreakMode = .byTruncatingTail
        l.frame = NSRect(x: inset, y: 3, width: 384 - inset, height: 16)
        l.autoresizingMask = [.width]
        addSubview(l)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(text)
    }
    required init?(coder: NSCoder) { fatalError("not used") }
}

/// "Today · Tue, Dec 1": the day header. Bold, in a darker grey than a disabled plain item (that was 1.9:1 on the menu), left edge like the event rows.
final class DayHeaderView: NSView {
    init(text: String) {
        super.init(frame: NSRect(x: 0, y: 0, width: 400, height: 22))
        autoresizingMask = [.width]
        let l = PassthroughLabel(labelWithString: text)
        l.font = NSFont.boldSystemFont(ofSize: 12)
        l.textColor = NSColor.labelColor.withAlphaComponent(0.7)
        l.lineBreakMode = .byTruncatingTail
        l.frame = NSRect(x: 14, y: 3, width: 370, height: 16)
        l.autoresizingMask = [.width]
        addSubview(l)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(text)
    }
    required init?(coder: NSCoder) { fatalError("not used") }
}

/// One event row: the row (left) opens the event in the Calendar app, the Join pill (right) starts the call. Two separate targets.
final class EventRowView: NSView {
    private let label: PassthroughLabel
    private let pill: JoinPill?
    private let onOpen: () -> Void
    private let onJoin: () -> Void
    private var hoveringEvent = false { didSet { needsDisplay = true } }
    private let text: String, dot: NSColor?, who: String?

    /// `dot` and `who` (two or more accounts ticked, REQ-ACC-07): the calendar's colour dot (the "● " in `text`) and the account's short name (the end of `text`).
    init(text: String, live: Bool, hasJoin: Bool, title: String, spoken: String, onOpen: @escaping () -> Void, onJoin: @escaping () -> Void,
         dot: NSColor? = nil, who: String? = nil) {
        self.text = text; self.dot = dot; self.who = who
        label = PassthroughLabel(labelWithString: text)
        label.font = live ? NSFont.boldSystemFont(ofSize: 13) : NSFont.menuFont(ofSize: 0)
        label.lineBreakMode = .byTruncatingTail
        self.onOpen = onOpen
        self.onJoin = onJoin
        if hasJoin { let p = JoinPill(frame: NSRect(x: 0, y: 0, width: 60, height: 22)); p.onClick = onJoin; p.setAccessibilityLabel("Join \(title)"); pill = p } else { pill = nil }
        super.init(frame: NSRect(x: 0, y: 0, width: 400, height: 28))
        autoresizingMask = [.width]
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(spoken)
        addSubview(label)
        if let p = pill { addSubview(p) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    /// What a click on the row, or on its Join button, does (the tests call these instead of the mouse).
    func clickRow() { onOpen() }
    func clickJoin() { onJoin() }
    private var eventAreaMaxX: CGFloat { (pill?.frame.minX ?? bounds.width) - 6 }

    override func layout() {
        super.layout()
        pill?.frame = NSRect(x: bounds.width - 60 - 10, y: (bounds.height - 22) / 2, width: 60, height: 22)
        label.frame = NSRect(x: 14, y: (bounds.height - 17) / 2, width: max(0, eventAreaMaxX - 14 - 4), height: 17)
    }

    /// Hover, or the keyboard highlight of the menu (arrow keys, Control-F8): the same selected look as a normal menu row.
    private var selected: Bool { hoveringEvent || enclosingMenuItem?.isHighlighted == true }
    override func accessibilityPerformPress() -> Bool { enclosingMenuItem?.menu?.cancelTracking(); onOpen(); return true }

    override func draw(_ dirtyRect: NSRect) {
        let on = selected
        let ink: NSColor = on ? .selectedMenuItemTextColor : .labelColor
        if dot == nil { if label.textColor != ink { label.textColor = ink } } else { paintLabel(ink) }
        guard on else { return }
        let shape = NSBezierPath(roundedRect: NSRect(x: 5, y: 1, width: max(0, eventAreaMaxX - 5), height: bounds.height - 2), xRadius: 5, yRadius: 5)
        NSColor.selectedContentBackgroundColor.setFill()
        shape.fill()
        if NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast {
            NSColor.labelColor.withAlphaComponent(0.6).setStroke(); shape.lineWidth = 1; shape.stroke()
        }
    }
    /// The text with its calendar dot in the calendar's colour and the account name quieter than the title.
    private func paintLabel(_ ink: NSColor) {
        let a = NSMutableAttributedString(string: text, attributes: [.font: label.font as Any, .foregroundColor: ink])
        let ns = text as NSString
        let dotRange = ns.range(of: "● ")
        if let d = dot, dotRange.location != NSNotFound { a.addAttribute(.foregroundColor, value: d, range: NSRange(location: dotRange.location, length: 1)) }
        if let w = who, text.hasSuffix(w) { a.addAttribute(.foregroundColor, value: ink.withAlphaComponent(0.6), range: NSRange(location: ns.length - (w as NSString).length, length: (w as NSString).length)) }
        if label.attributedStringValue != a { label.attributedStringValue = a }
    }
    private func track(_ e: NSEvent) { hoveringEvent = convert(e.locationInWindow, from: nil).x < eventAreaMaxX }
    override func mouseEntered(with event: NSEvent) { track(event) }
    override func mouseMoved(with event: NSEvent) { track(event) }
    override func mouseExited(with event: NSEvent) { hoveringEvent = false }
    override func mouseUp(with event: NSEvent) { enclosingMenuItem?.menu?.cancelTracking(); onOpen() }
}

