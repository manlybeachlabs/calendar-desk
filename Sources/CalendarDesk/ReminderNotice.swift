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
            if let k = key { Text(k).font(.system(size: big ? 12 : 10, weight: .medium)).opacity(0.65)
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
}

/// REQ-REM-02/03: the small notice in the top-right corner.
struct ReminderNotice: View {
    var rows: [ReminderRow]
    var more = 0
    var actions: NoticeActions? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                if i > 0 { Divider().padding(.leading, 26).padding(.vertical, 8) }
                row(r, single: rows.count == 1 && more == 0)
            }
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
    func row(_ m: ReminderRow, single: Bool) -> some View {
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
                    if let c = m.service { PillButton(title: "Join", symbol: "video.fill", prominent: true, action: actions.map { a in { a.join(m.key) } }); Text(c).font(.system(size: 11)).foregroundColor(.secondary) }
                    else { PillButton(title: "Open Event", symbol: "calendar", action: actions.map { a in { a.join(m.key) } }); Text("No call link").font(.system(size: 11)).foregroundColor(.secondary) }
                    Spacer()
                    if single { PillButton(title: "Dismiss", action: actions.map { a in { a.dismiss(m.key) } }) }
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
    private var panel: NoticePanel?
    private var host: NSHostingView<AnyView>?
    var isVisible: Bool { panel?.isVisible == true }

    func show(rows: [ReminderRow], more: Int, actions: NoticeActions, screen: NSScreen) {
        let view = AnyView(ReminderNotice(rows: rows, more: more, actions: actions).environment(\.realMaterial, true))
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
            fx.wantsLayer = true; fx.layer?.cornerRadius = 16; fx.layer?.masksToBounds = true
            if #available(macOS 13.0, *) { fx.layer?.cornerCurve = .continuous }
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
    }

    /// Top right of the screen's usable area (under the menu bar): 12 pt from the top, 12 pt from the right edge.
    static func frame(visible: NSRect, size: NSSize) -> NSRect {
        NSRect(x: visible.maxX - 12 - size.width, y: visible.maxY - 12 - size.height, width: size.width, height: size.height)
    }

    func hide() { panel?.orderOut(nil) }
}
