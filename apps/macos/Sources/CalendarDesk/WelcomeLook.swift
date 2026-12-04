import Cocoa

// MARK: - The look of the Welcome window: brand gradient, white pill button, thin progress bar
// The window is always drawn in dark appearance (see FirstRunWindow.build), so these views use fixed colours, never dynamic ones.

var reduceMotionOn: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

/// The window's content view: a full-bleed purple gradient with two soft glows. It follows the APP's light/dark appearance
/// (the window itself is forced dark), so it observes NSApp's effective appearance.
final class WelcomeBackdropView: NSView {
    private var observation: NSKeyValueObservation?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        setAccessibilityElement(false)
        observation = NSApplication.shared.observe(\.effectiveAppearance) { [weak self] _, _ in
            DispatchQueue.main.async { self?.needsDisplay = true }
        }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private static func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }

    override func draw(_ dirtyRect: NSRect) {
        let dark = Brand.isDark(NSApplication.shared.effectiveAppearance)
        let (from, to, glowA, glowB) = dark
            ? (Self.rgb(0x4B37B8), Self.rgb(0x1C1446), Self.rgb(0x8C78F0, 0.40), Self.rgb(0xB05FC0, 0.22))
            : (Self.rgb(0x5E49D4), Self.rgb(0x3E2AB0), Self.rgb(0xB8A9FF, 0.22), Self.rgb(0xE08BE0, 0.22))
        NSGradient(starting: from, ending: to)?.draw(in: bounds, angle: -45)   // top-left to bottom-right
        NSGraphicsContext.saveGraphicsState()
        bounds.clip()
        func glow(_ color: NSColor, x: CGFloat, y: CGFloat, radius: CGFloat) {
            let c = NSPoint(x: bounds.width * x, y: bounds.height * y)
            NSGradient(starting: color, ending: color.withAlphaComponent(0))?.draw(fromCenter: c, radius: 0, toCenter: c, radius: radius, options: [])
        }
        glow(glowA, x: 0.18, y: 0.85, radius: bounds.width * 0.60)
        glow(glowB, x: 0.90, y: 0.08, radius: bounds.width * 0.50)
        NSGraphicsContext.restoreGraphicsState()
    }
}

/// The one main button: a white pill with a purple label (fixed light-appearance purple #6450D5).
final class WelcomeButton: NSButton {
    static let labelColor = NSColor(srgbRed: 0x64 / 255.0, green: 0x50 / 255.0, blue: 0xD5 / 255.0, alpha: 1)
    override var title: String { didSet { invalidateIntrinsicContentSize(); needsDisplay = true } }
    override var isEnabled: Bool { didSet { needsDisplay = true } }

    private var labelWidth: CGFloat {
        NSAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: 15, weight: .semibold)]).size().width
    }
    override var intrinsicContentSize: NSSize { NSSize(width: max(180, ceil(labelWidth) + 56), height: 40) }
    override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsets() }

    private var pill: NSBezierPath { NSBezierPath(roundedRect: bounds, xRadius: 20, yRadius: 20) }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.withAlphaComponent(!isEnabled ? 0.8 : (isHighlighted ? 0.85 : 1)).setFill()   // disabled: still a clear pill, its label paler
        pill.fill()
        let para = NSMutableParagraphStyle(); para.alignment = .center
        let text = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 15, weight: .semibold),
            .foregroundColor: Self.labelColor.withAlphaComponent(isEnabled ? 1 : 0.5), .paragraphStyle: para])
        let h = text.size().height
        text.draw(in: NSRect(x: 8, y: (bounds.height - h) / 2, width: bounds.width - 16, height: h))
    }
    override func drawFocusRingMask() { pill.fill() }
    override var focusRingMaskBounds: NSRect { bounds }
}

/// A thin rounded progress bar: white fill on a pale track. `doubleValue` is 0 to 100.
final class WelcomeProgressBar: NSView {
    private let fill = CALayer()
    var doubleValue: Double = 0 {
        didSet {
            doubleValue = min(max(doubleValue, 0), 100)
            guard doubleValue != oldValue else { return }
            setAccessibilityValue(NSNumber(value: Int(doubleValue.rounded())))
            updateFill(animated: window?.isVisible == true && !reduceMotionOn)
        }
    }
    override var intrinsicContentSize: NSSize { NSSize(width: 320, height: 8) }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.white.withAlphaComponent(0.22).cgColor
        layer?.cornerRadius = 4
        layer?.masksToBounds = true
        fill.backgroundColor = NSColor.white.cgColor
        fill.cornerRadius = 4
        fill.anchorPoint = .zero
        layer?.addSublayer(fill)
        setAccessibilityElement(true)
        setAccessibilityRole(.progressIndicator)
        setAccessibilityEnabled(true)   // a progress bar is never "dimmed"
        setAccessibilityLabel("Setup progress")
        setAccessibilityValue(NSNumber(value: 0))
        setAccessibilityMinValue(NSNumber(value: 0)); setAccessibilityMaxValue(NSNumber(value: 100))   // VoiceOver says "40 percent"
        setAccessibilityIdentifier("progress")
        updateFill(animated: false)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layout() { super.layout(); updateFill(animated: false) }

    private func updateFill(animated: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        if animated { CATransaction.setAnimationDuration(0.25) }
        fill.frame = CGRect(x: 0, y: 0, width: bounds.width * CGFloat(doubleValue / 100), height: bounds.height)
        CATransaction.commit()
    }
}
