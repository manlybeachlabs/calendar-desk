import Cocoa
import SwiftUI

// MARK: - The notice (REQ-REM-01 to 09, 40 to 43): the views, drawn by the real panel and by `--reminder-preview`

extension Color {
    /// "#rrggbb"; the accent when missing or unreadable.
    init(hex: String?) {
        guard let h = hex?.trimmingCharacters(in: CharacterSet(charactersIn: "#")), h.count == 6, let v = UInt32(h, radix: 16) else { self = .accentColor; return }
        self = Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

/// In the real window the system material (`NSVisualEffectView`) sits behind the view, so the card draws only its hairline; the picture
/// made offscreen cannot blur what is behind it and shows the material's tint instead.
private struct RealMaterialKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var realMaterial: Bool { get { self[RealMaterialKey.self] } set { self[RealMaterialKey.self] = newValue } } }

/// The tint of the system material, for the offscreen picture (light: .popover over a bright wallpaper; dark: over a dark one).
struct MaterialCard: ViewModifier {
    @Environment(\.colorScheme) var scheme
    @Environment(\.realMaterial) var real
    var radius: CGFloat
    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(real ? Color.clear : (scheme == .dark ? Color(white: 0.17).opacity(0.86) : Color(white: 0.97).opacity(0.86))))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(scheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.08), lineWidth: 0.5))
            .shadow(color: .black.opacity(real ? 0 : (scheme == .dark ? 0.45 : 0.18)), radius: 14, y: 6)
    }
}

/// Native-looking push buttons drawn as shapes (offscreen drawing does not paint AppKit-backed SwiftUI buttons). With an `action` it is a real button.
struct PillButton: View {
    @Environment(\.colorScheme) var scheme
    var title: String; var symbol: String? = nil; var prominent = false; var key: String? = nil; var big = false
    var action: (() -> Void)? = nil
    var body: some View {
        if let action = action { Button(action: action) { face }.buttonStyle(.plain).accessibilityLabel(title) } else { face }
    }
    var face: some View {
        HStack(spacing: 5) {
            if let s = symbol { Image(systemName: s).font(.system(size: big ? 15 : 11, weight: .semibold)) }
            Text(title).font(.system(size: big ? 15 : 12, weight: prominent ? .semibold : .medium))
            if let k = key { Text(k).font(.system(size: big ? 12 : 10, weight: .medium)).lineLimit(1).fixedSize().opacity(0.65)   // ⌃⌥⌘K stays on one line
                .padding(.horizontal, 5).padding(.vertical, 1)
                .background(RoundedRectangle(cornerRadius: 4).strokeBorder((prominent ? Color.white : Color.primary).opacity(0.35), lineWidth: 0.7)) }
        }
        .foregroundColor(prominent ? .white : .primary)
        .padding(.horizontal, big ? 22 : 11).padding(.vertical, big ? 10 : 5)
        .background(Capsule().fill(prominent ? Color.accentColor : (scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.07))))
        .contentShape(Capsule())
    }
}

/// What the buttons of the notice do (nil in the preview pictures).
struct NoticeActions {
    var join: (String) -> Void          // Join (or Open Event, when there is no call link) of the meeting with this key
    var dismiss: (String) -> Void
    var dismissAll: () -> Void
    var openMenu: () -> Void
    var open: (String) -> Void          // a click on the row itself (not on a button): show the meeting's details in the Calendar window; not acted on
    var change: () -> Void = {}         // "Change…" of the shortcut line: Settings at Reminders
}

/// "⌃⇧J is used by another app · Change…" (REQ-KEY-04).
struct ShortcutTakenLine: View {
    var label: String; var size: CGFloat; var change: (() -> Void)?
    var body: some View {
        HStack(spacing: 4 * size / 11) {
            Text("\(label) \(ShortcutHint.takenText)").foregroundColor(.secondary)
            if let c = change { Button(action: c) { Text("Change…").foregroundColor(.accentColor) }.buttonStyle(.plain).focusable(false) }
            else { Text("Change…").foregroundColor(.accentColor) }
        }.font(.system(size: size)).lineLimit(1).minimumScaleFactor(0.7)
    }
}

/// A click on the row (title, details, colour bar, empty space) shows the meeting's details; the buttons inside keep their own clicks
/// (a SwiftUI Button takes the click before the tap gesture of a parent). A soft highlight follows the pointer.
struct NoticeRowFrame<Content: View>: View {
    var title: String
    var open: (() -> Void)?
    @ViewBuilder var content: Content
    @State private var hover = false
    var body: some View {
        if let open = open {
            content
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(hover ? 0.05 : 0)))
                .contentShape(Rectangle())
                .onTapGesture(perform: open)
                .onHover { hover = $0 }
                .padding(-6)
                .accessibilityAction(named: Text("Show details"), open)   // on the row's own element (VoiceOver: Actions, Show details)
        } else { content }
    }
}

/// REQ-REM-02/03: the small notice in the top-right corner.
struct ReminderNotice: View {
    var rows: [ReminderRow]
    var more = 0
    var actions: NoticeActions? = nil
    var shortcut = ShortcutHint.none
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                if i > 0 { Divider().padding(.leading, 26).padding(.vertical, 8) }
                NoticeRowFrame(title: r.title, open: actions.map { a in { a.open(r.key) } }) { row(r, single: rows.count == 1 && more == 0, key: i == 0 ? shortcut.held : nil) }
            }
            if let t = shortcut.taken { ShortcutTakenLine(label: t, size: 11, change: actions.map { a in { a.change() } }).padding(.top, 8).padding(.leading, 14) }
            if rows.count > 1 || more > 0 {
                Divider().padding(.vertical, 8)
                HStack {
                    if more > 0 {
                        if let a = actions { Button(action: a.openMenu) { Text("+\(more) more · open the menu").font(.system(size: 11)).foregroundColor(.secondary) }.buttonStyle(.plain) }
                        else { Text("+\(more) more · open the menu").font(.system(size: 11)).foregroundColor(.secondary) }
                    }
                    Spacer()
                    PillButton(title: "Dismiss All", action: actions.map { a in { a.dismissAll() } })
                }
            }
        }
        .padding(12)
        .frame(width: 360, alignment: .leading)
        .modifier(MaterialCard(radius: 16))
    }
    func row(_ m: ReminderRow, single: Bool, key: String? = nil) -> some View {
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(Color(hex: m.colorHex)).frame(width: 4, height: 38).padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(m.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(m.pill).font(.system(size: 11, weight: .semibold)).monospacedDigit()
                        .foregroundColor(m.urgent ? .white : .secondary)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(m.urgent ? Color.red : Color.primary.opacity(0.08)))
                }
                Text(m.detail).font(.system(size: 11)).foregroundColor(.secondary).lineLimit(1)
                HStack(spacing: 6) {
                    if let c = m.service { PillButton(title: "Join", symbol: "video.fill", prominent: true, key: key, action: actions.map { a in { a.join(m.key) } }).fixedSize(); Text(c).font(.system(size: 11)).foregroundColor(.secondary).lineLimit(1) }
                    else { PillButton(title: "Open Event", symbol: "calendar", key: key, action: actions.map { a in { a.join(m.key) } }).fixedSize(); Text("No call link").font(.system(size: 11)).foregroundColor(.secondary).lineLimit(1) }
                    Spacer()
                    if single { PillButton(title: "Dismiss", action: actions.map { a in { a.dismiss(m.key) } }).fixedSize() }
                }.padding(.top, 5)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(m.title), \(m.detail), \(m.pill)")
    }
}

// MARK: - The panel

/// A panel that never takes the keyboard focus (REQ-REM-01).
final class NoticePanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// REQ-REM-43: never in a screen share. NEXTCAL_ALLOW_CAPTURE=1 (developers only) lets screenshots of the evidence see the panels.
var reminderSharingType: NSWindow.SharingType {
    ProcessInfo.processInfo.environment["NEXTCAL_ALLOW_CAPTURE"] == "1" ? .readOnly : .none
}

/// Opens and updates the notice. All windows of the reminders: borderless panels, never in a screen share (`sharingType = .none`, REQ-REM-43).
final class NoticeController {
    private(set) var panel: NoticePanel?
    private var host: NSHostingView<AnyView>?
    var isVisible: Bool { panel?.isVisible == true }

    func show(rows: [ReminderRow], more: Int, actions: NoticeActions, screen: NSScreen, shortcut: ShortcutHint = .none) {
        let view = AnyView(ReminderNotice(rows: rows, more: more, actions: actions, shortcut: shortcut).environment(\.realMaterial, true))
        if panel == nil {
            let p = NoticePanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 120), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = true
            p.isFloatingPanel = true   // before the level: setting it afterwards puts the panel back on the floating level
            p.level = .statusBar
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            p.sharingType = reminderSharingType
            p.hidesOnDeactivate = false; p.isReleasedWhenClosed = false
            p.setAccessibilityLabel("Meeting reminder")
            let fx = NSVisualEffectView(); fx.material = .popover; fx.blendingMode = .behindWindow; fx.state = .active
            // A behind-window material is not clipped by a layer's corner radius (the corners showed white); the mask image is what rounds
            // it, and the window's shadow follows what is drawn (invalidateShadow after every change).
            fx.maskImage = NoticeController.roundedMask(radius: 16)
            let h = NSHostingView(rootView: view)
            h.autoresizingMask = [.width, .height]; h.frame = fx.bounds
            fx.addSubview(h)
            p.contentView = fx
            panel = p; host = h
        }
        host?.rootView = view
        guard let p = panel, let h = host else { return }
        let size = NSSize(width: 360, height: ceil(h.fittingSize.height))
        p.setFrame(NoticeController.frame(visible: screen.visibleFrame, size: size), display: true)
        if !p.isVisible { p.orderFrontRegardless() }
        p.invalidateShadow()
        DispatchQueue.main.async { [weak p] in p?.invalidateShadow() }   // again once the hosted view has laid out
    }

    /// A resizable rounded rectangle: the corners keep their radius, the middle stretches.
    static func roundedMask(radius r: CGFloat) -> NSImage {
        let cap = ceil(r * 1.6)   // a continuous corner bends over about 1.53 x its radius: the fixed corners must hold all of it
        let side = cap * 2 + 2
        let img = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            guard let cg = NSGraphicsContext.current?.cgContext else { return false }
            // the same continuous corner as the card's hairline (SwiftUI .continuous), so no sliver of material shows outside it
            cg.addPath(RoundedRectangle(cornerRadius: r, style: .continuous).path(in: rect).cgPath); cg.setFillColor(NSColor.black.cgColor); cg.fillPath(); return true
        }
        img.capInsets = NSEdgeInsets(top: cap, left: cap, bottom: cap, right: cap)
        img.resizingMode = .stretch
        return img
    }

    /// Top right of the screen's usable area (under the menu bar): 12 pt from the top, 12 pt from the right edge.
    static func frame(visible: NSRect, size: NSSize) -> NSRect {
        NSRect(x: visible.maxX - 12 - size.width, y: visible.maxY - 12 - size.height, width: size.width, height: size.height)
    }

    func hide() { panel?.orderOut(nil) }
}

// MARK: - `--notice-corner-check`: the window behind the rounded card is clear (the owner saw square corners, 3 Dec 2026)

extension NoticeController {
    /// Builds the real notice panel (one meeting, then two with Dismiss All) and checks what makes the corners clean: the window is not
    /// opaque, its background is clear, it has the system shadow (computed from what is drawn), and the material's mask, drawn at the
    /// panel's real size, is fully transparent outside the 16 pt radius and fully opaque inside. Prints one line per check.
    static func cornerCheckReport() -> (lines: [String], failed: Bool) {
        _ = NSApplication.shared
        let none = NoticeActions(join: { _ in }, dismiss: { _ in }, dismissAll: {}, openMenu: {}, open: { _ in })
        var out: [String] = [], failed = false
        func check(_ ok: Bool, _ what: String) { out.append((ok ? "ok    " : "FAIL  ") + what); if !ok { failed = true } }
        guard let screen = NSScreen.screens.first else { return (["no screen"], true) }
        let cases: [(String, [ReminderRow])] = [("one meeting", [PreviewData.design.row("in 2 min")]),
                                                ("two meetings", [PreviewData.design.row("in 2 min"), PreviewData.sync.row("in 2 min")])]
        for (name, rows) in cases {
            let c = NoticeController()
            c.show(rows: rows, more: 0, actions: none, screen: screen)
            guard let p = c.panel, let fx = p.contentView as? NSVisualEffectView else { check(false, "\(name): no panel"); continue }
            let size = p.frame.size
            out.append("\(name): \(Int(size.width)) x \(Int(size.height)) pt")
            check(!p.isOpaque, "\(name): window not opaque")
            check((p.backgroundColor.usingColorSpace(.sRGB)?.alphaComponent ?? 1) == 0, "\(name): window background clear")
            check(p.hasShadow, "\(name): system shadow on (follows the drawn, rounded shape)")
            check(fx.maskImage != nil, "\(name): the material is rounded by its mask image (a layer corner radius does not clip a behind-window material)")
            // what the notice draws itself (SwiftUI, over the material): nothing in the corners, so a future background cannot bring them back
            if let host = fx.subviews.first, let r = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: r)
                let W = r.pixelsWide, H = r.pixelsHigh
                let corners = [(0, 0), (W - 1, 0), (0, H - 1), (W - 1, H - 1)].map { r.colorAt(x: $0.0, y: $0.1)?.alphaComponent ?? -1 }
                check(corners.allSatisfy { $0 == 0 }, "\(name): the notice's own drawing leaves the four corner pixels empty")
            }
            guard let mask = fx.maskImage else { continue }
            for scale in [1, 2] {   // 1x and Retina (2 pixels per point): the mask is drawn by a handler, so it is sharp at both
                let w = Int(size.width) * scale, h = Int(size.height) * scale, s = scale
                guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                                 isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { continue }
                rep.size = size
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
                mask.draw(in: NSRect(origin: .zero, size: size))
                NSGraphicsContext.restoreGraphicsState()
                func alpha(_ x: Int, _ y: Int) -> CGFloat { rep.colorAt(x: x, y: y)?.alphaComponent ?? -1 }
                // outside the radius: the corner pixel and one 3 pt in along the diagonal (a 16 pt corner leaves about 5 pt of the diagonal out; 8 pt in is inside)
                let o = 3 * s, i = 8 * s
                let outside = [(0, 0), (o, o), (w - 1, 0), (w - 1 - o, o), (0, h - 1), (o, h - 1 - o), (w - 1, h - 1), (w - 1 - o, h - 1 - o)]
                check(outside.allSatisfy { alpha($0.0, $0.1) == 0 }, "\(name) @\(scale)x: all four corners transparent outside the radius")
                let inside = [(i, i), (w - 1 - i, i), (i, h - 1 - i), (w - 1 - i, h - 1 - i), (w / 2, 0), (0, h / 2), (w / 2, h / 2)]
                check(inside.allSatisfy { alpha($0.0, $0.1) == 1 }, "\(name) @\(scale)x: opaque inside the radius and along the straight edges")
            }
            c.hide()
        }
        return (out, failed)
    }
}
