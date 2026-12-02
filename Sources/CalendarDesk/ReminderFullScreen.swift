import Cocoa
import SwiftUI

// MARK: - The full-screen reminder (REQ-REM-30 to 37, 41, 43)
// Meant to be impossible to miss and readable from across the room: every screen is blurred and dimmed, and on the screen in use a card
// about 70 % of the screen's width says "STARTING NOW" with the title at 64 pt or more and a large Join button.

/// What the buttons of the card do (nil in the preview pictures).
struct FullScreenActions {
    var join: (Int) -> Void     // Join (or Open Event) of row i
    var dismiss: () -> Void     // Dismiss (All)
    var snooze: () -> Void
    var openMenu: () -> Void
}

struct KeyCap: View {
    var label: String; var size: CGFloat; var color: Color = .primary
    var body: some View {
        Text(label).font(.system(size: size, weight: .medium)).foregroundColor(color.opacity(0.75))
            .padding(.horizontal, size * 0.4).padding(.vertical, size * 0.1)
            .background(RoundedRectangle(cornerRadius: size * 0.3).strokeBorder(color.opacity(0.4), lineWidth: 1))
    }
}

/// The large Join / Open Event button.
struct BigJoinButton: View {
    var row: ReminderRow; var key: String; var height: CGFloat; var text: CGFloat; var minWidth: CGFloat; var fixedWidth: CGFloat? = nil
    var action: (() -> Void)?
    var body: some View {
        let face = HStack(spacing: text * 0.5) {
            Image(systemName: row.service == nil ? "calendar" : "video.fill").font(.system(size: text, weight: .semibold))
            Text(row.service.map { "Join \($0)" } ?? "Open Event").font(.system(size: text, weight: .semibold))
            KeyCap(label: key, size: text * 0.6, color: .white)
        }
        .foregroundColor(.white)
        .padding(.horizontal, text * 1.2)
        .frame(minWidth: fixedWidth == nil ? minWidth : nil, minHeight: height)
        .frame(width: fixedWidth)
        .background(RoundedRectangle(cornerRadius: height * 0.28, style: .continuous).fill(Color.accentColor))
        .contentShape(RoundedRectangle(cornerRadius: height * 0.28, style: .continuous))
        if let a = action { Button(action: a) { face }.buttonStyle(.plain).focusable(false).accessibilityLabel(row.service.map { "Join \($0)" } ?? "Open Event") } else { face }
    }
}

/// The card. `screenWidth` sets its size (70 %) and, from a 1512 pt wide screen up, the type scales with it.
struct FullScreenCard: View {
    @Environment(\.colorScheme) var scheme
    var card: FullCard
    var screenWidth: CGFloat
    var actions: FullScreenActions? = nil
    var f: CGFloat { max(1, screenWidth / 1512) }
    var total: Int { card.rows.count + card.more }
    /// Solid, not the vibrant label colour: the card sits in the blurred backdrop, which would turn a default title grey.
    var titleColor: Color { scheme == .dark ? .white : Color(white: 0.08) }
    var body: some View {
        VStack(spacing: 22 * f) {
            HStack(spacing: 12 * f) {
                Circle().fill(Color.red).frame(width: 20 * f, height: 20 * f)
                Text(total > 1 ? "\(total) MEETINGS STARTING NOW" : "STARTING NOW").font(.system(size: 20 * f, weight: .semibold)).tracking(3.6 * f).foregroundColor(.secondary)
            }
            if card.rows.count == 1, let m = card.rows.first {
                Text(m.title).font(.system(size: 64 * f, weight: .bold)).foregroundColor(titleColor).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.5)
                    .fixedSize(horizontal: false, vertical: true)
                detail(m, size: 26 * f)
                BigJoinButton(row: m, key: "↩", height: 72 * f, text: 28 * f, minWidth: 360 * f, action: actions.map { a in { a.join(0) } }).padding(.top, 14 * f)
            } else {
                VStack(spacing: 20 * f) {
                    ForEach(Array(card.rows.enumerated()), id: \.offset) { i, m in
                        HStack(spacing: 24 * f) {
                            VStack(alignment: .leading, spacing: 6 * f) {
                                Text(m.title).font(.system(size: 38 * f, weight: .bold)).foregroundColor(titleColor).lineLimit(1).minimumScaleFactor(0.6)
                                detail(m, size: 20 * f)
                            }
                            Spacer(minLength: 12 * f)
                            BigJoinButton(row: m, key: i == 0 ? "↩" : "\(i + 1)", height: 60 * f, text: 22 * f, minWidth: 340 * f, fixedWidth: 340 * f, action: actions.map { a in { a.join(i) } })
                        }
                    }
                }
            }
            HStack(spacing: 28 * f) {
                dismiss
                if card.canSnooze { snooze }
            }.padding(.top, 6 * f)
            if card.more > 0 {
                // text only: a menu opened from here would sit under the card (REQ-REM-36: the rest are in the notice after Dismiss)
                Text("+\(card.more) more after Dismiss").font(.system(size: 20 * f)).foregroundColor(.secondary)
            }
        }
        .padding(56 * f)
        .frame(width: screenWidth * 0.70)
        .background(RoundedRectangle(cornerRadius: 36 * f, style: .continuous).fill(scheme == .dark ? Color(white: 0.14) : Color(white: 0.98))
            .shadow(color: .black.opacity(0.35), radius: 40 * f, y: 16 * f))   // the shadow belongs to the card's shape only, never to its text
        .overlay(RoundedRectangle(cornerRadius: 36 * f, style: .continuous).strokeBorder(scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.08), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(total > 1 ? "\(total) meetings starting now" : "Meeting starting now: \(card.rows.first?.title ?? "")")
    }
    func detail(_ m: ReminderRow, size: CGFloat) -> some View {
        HStack(spacing: 10 * f) {
            RoundedRectangle(cornerRadius: 2).fill(Color(hex: m.colorHex)).frame(width: 5 * f, height: size * 1.1)
            Text(m.detail).font(.system(size: size)).foregroundColor(.secondary).lineLimit(1)
        }
    }
    var dismiss: some View {
        let face = HStack(spacing: 12 * f) {
            Text(card.rows.count + card.more > 1 ? "Dismiss All" : "Dismiss").font(.system(size: 22 * f, weight: .medium))
            KeyCap(label: "esc", size: 14 * f)
        }
        .foregroundColor(.primary)
        .padding(.horizontal, 28 * f).padding(.vertical, 12 * f)
        .background(Capsule().fill(scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.07)))
        .contentShape(Capsule())
        return Group { if let a = actions { Button(action: a.dismiss) { face }.buttonStyle(.plain).focusable(false) } else { face } }
    }
    var snooze: some View {
        let face = HStack(spacing: 10 * f) {
            Image(systemName: "moon.zzz").font(.system(size: 18 * f))
            Text("Snooze 1 minute").font(.system(size: 20 * f, weight: .medium))
            KeyCap(label: "S", size: 14 * f, color: .secondary)
        }
        .foregroundColor(.secondary).padding(.horizontal, 12 * f).padding(.vertical, 8 * f).contentShape(Rectangle())
        return Group { if let a = actions { Button(action: a.snooze) { face }.buttonStyle(.plain).focusable(false) } else { face } }
    }
}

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

    /// Dim over the blur: about 55 % in light mode, 72 % in dark (REQ-REM-30, the coordinator's change to the early look).
    static func dimAlpha(dark: Bool) -> CGFloat { dark ? 0.72 : 0.55 }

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
        let view = AnyView(FullScreenCard(card: card, screenWidth: target.frame.width, actions: actions))
        host?.rootView = view
        if let h = host, let p = panels.first(where: { $0.takesKeys }) {
            let size = h.fittingSize
            h.frame = NSRect(x: (p.frame.width - size.width) / 2, y: (p.frame.height - size.height) / 2, width: size.width, height: size.height)
        }
        if first { shownAt = Date(); activateApp() }
        if first || rebuilt {   // new panels after a screen change must come to the front again, the card's one with the keys
            for p in panels where !p.takesKeys { p.orderFrontRegardless() }
            panels.first(where: { $0.takesKeys })?.makeKeyAndOrderFront(nil)
            panels.first(where: { $0.takesKeys })?.orderFrontRegardless()
        }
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
            let fx = NSVisualEffectView(frame: NSRect(origin: .zero, size: s.frame.size))
            fx.material = .fullScreenUI; fx.blendingMode = .behindWindow; fx.state = .active
            fx.autoresizingMask = [.width, .height]
            let dim = NSView(frame: fx.bounds); dim.wantsLayer = true; dim.autoresizingMask = [.width, .height]
            dim.layer?.backgroundColor = NSColor.black.withAlphaComponent(FullScreenController.dimAlpha(dark: dark)).cgColor
            fx.addSubview(dim)
            p.contentView = fx
            if p.takesKeys {
                let h = NSHostingView(rootView: AnyView(EmptyView()))
                fx.addSubview(h); host = h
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
