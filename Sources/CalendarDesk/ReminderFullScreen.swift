import Cocoa
import SwiftUI

// MARK: - The full-screen reminder (REQ-REM-30 to 37, 41, 43)
// Meant to be impossible to miss and readable from across the room: every screen is Liquid Glass (the desktop blurred, no dim), and on the
// screen in use one centred block shows the start time as a large clock, the title and Join (FullScreenGlassB).

// MARK: - The panels

/// One borderless panel per screen. The one with the card takes the keyboard.
/// Non-activating: since macOS 14 an app may be refused activation (it is cooperative), so the card panel takes the keyboard
/// on its own, as Spotlight does; otherwise Esc and Return would go to the app behind.
final class FullScreenPanel: NSPanel {
    var takesKeys = false
    var onKey: ((String) -> Void)?
    override var canBecomeKey: Bool { takesKeys }
    override var canBecomeMain: Bool { false }
    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 36, 76: onKey?("return")
        case 53: onKey?("esc")
        default: if let c = event.charactersIgnoringModifiers?.lowercased(), !c.isEmpty { onKey?(c) }
        }   // no super: a key here is never a beep or a keystroke for someone else
    }
    override func cancelOperation(_ sender: Any?) { onKey?("esc") }
}

final class FullScreenController {
    var onKey: (String) -> Void = { _ in }
    private var panels: [FullScreenPanel] = []
    private var host: NSHostingView<AnyView>?
    private var frames: [NSRect] = []
    private var cardFrame = NSRect.zero
    private var previousApp: NSRunningApplication?
    private(set) var shownAt: Date?
    var isVisible: Bool { shownAt != nil }

    func show(card: FullCard, actions: FullScreenActions, cardScreen: NSScreen) {
        let screens = NSScreen.screens
        let dark = Brand.isDark(NSApp.effectiveAppearance)
        let first = shownAt == nil
        if first { previousApp = NSWorkspace.shared.frontmostApplication.flatMap { $0.processIdentifier == getpid() ? nil : $0 } }
        // One card keeps its screen while it is up (the screen in use changes once Calendar Desk is in front); it moves only
        // when the screens themselves change.
        let screensChanged = frames != screens.map({ $0.frame })
        let target = (!first && !screensChanged ? screens.first { $0.frame == cardFrame } : nil) ?? cardScreen
        var rebuilt = false
        if panels.isEmpty || screensChanged || cardFrame != target.frame { build(screens: screens, cardScreen: target, dark: dark); rebuilt = true }
        let view = AnyView(FullScreenGlassB(card: card, screenWidth: target.frame.width, screenHeight: target.frame.height, actions: actions))
        host?.rootView = view
        if first {
            shownAt = Date(); activateApp()
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { for p in panels { p.alphaValue = 0 } }   // faded in below
        }
        if first || rebuilt {   // new panels after a screen change must come to the front again, the card's one with the keys
            for p in panels where !p.takesKeys { p.orderFrontRegardless() }
            panels.first(where: { $0.takesKeys })?.makeKeyAndOrderFront(nil)
            panels.first(where: { $0.takesKeys })?.orderFrontRegardless()
            if first && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                NSAnimationContext.runAnimationGroup { c in c.duration = 0.25; for p in panels { p.animator().alphaValue = 1 } }
            }
        }
    }

    /// The screen's glass: the system glass (macOS 26+), a material before that, a solid colour with Reduce Transparency. No dim layer.
    static func backdrop(size: CGSize, dark: Bool) -> NSView {
        let frame = NSRect(origin: .zero, size: size)
        if NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
            let v = SolidBackdropView(frame: frame); v.autoresizingMask = [.width, .height]
            return v
        }
        if #available(macOS 26, *) {
            let g = NSGlassEffectView(frame: frame)
            g.style = .regular; g.cornerRadius = 0; g.autoresizingMask = [.width, .height]
            let holder = GlassBackdropView(frame: frame); holder.autoresizingMask = [.width, .height]
            holder.glass = g; holder.addSubview(g); holder.viewDidChangeEffectiveAppearance()
            return holder
        }
        let fx = NSVisualEffectView(frame: frame)
        fx.material = .fullScreenUI; fx.blendingMode = .behindWindow; fx.state = .active; fx.autoresizingMask = [.width, .height]
        let tint = NSView(frame: fx.bounds); tint.wantsLayer = true; tint.autoresizingMask = [.width, .height]
        tint.layer?.backgroundColor = (dark ? NSColor.black : NSColor.white).withAlphaComponent(0.15).cgColor
        fx.addSubview(tint)
        return fx
    }

    private func build(screens: [NSScreen], cardScreen: NSScreen, dark: Bool) {
        panels.forEach { $0.orderOut(nil) }
        panels = screens.map { s in
            let p = FullScreenPanel(contentRect: s.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false, screen: s)
            p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false
            p.level = .screenSaver   // above everything, also over full-screen apps
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            p.sharingType = reminderSharingType
            p.hidesOnDeactivate = false; p.isReleasedWhenClosed = false
            p.setFrame(s.frame, display: false)
            p.takesKeys = s.frame == cardScreen.frame
            p.onKey = { [weak self] k in self?.onKey(k) }
            let fx = FullScreenController.backdrop(size: s.frame.size, dark: dark)
            p.contentView = fx
            if p.takesKeys {
                let h = NSHostingView(rootView: AnyView(EmptyView()))
                h.frame = fx.bounds; h.autoresizingMask = [.width, .height]
                (fx as? GlassBackdropView)?.addContent(h) ?? fx.addSubview(h); host = h
            }
            return p
        }
        frames = screens.map { $0.frame }; cardFrame = cardScreen.frame
    }

    /// `restoreFocus`: Dismiss and Snooze give the keyboard back to the app that was in front (Join opens another app: no).
    func hide(restoreFocus: Bool) {
        guard shownAt != nil || !panels.isEmpty else { return }
        panels.forEach { $0.orderOut(nil) }
        panels = []; host = nil; frames = []
        shownAt = nil
        let prev = previousApp; previousApp = nil
        if restoreFocus, let p = prev, !p.isTerminated { p.activate() }
    }
}

/// Holds the system glass and the SwiftUI content next to each other (the content is a plain subview, drawn over the glass). The glass's
/// light tint follows the appearance, also when it changes while the reminder is up (Auto appearance at sunset).
final class GlassBackdropView: NSView {
    var glass: NSView?
    func addContent(_ v: NSView) { addSubview(v) }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        if #available(macOS 26, *), let g = glass as? NSGlassEffectView {
            g.tintColor = Brand.isDark(effectiveAppearance) ? NSColor.black.withAlphaComponent(0.15) : NSColor.white.withAlphaComponent(0.12)
        }
    }
}

/// Reduce Transparency: a solid window background that follows the appearance.
final class SolidBackdropView: NSView {
    override init(frame: NSRect) { super.init(frame: frame); wantsLayer = true }
    required init?(coder: NSCoder) { fatalError() }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { effectiveAppearance.performAsCurrentDrawingAppearance { layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor } }
}
