import Cocoa
import SwiftUI

// MARK: - The full-screen reminder (Liquid Glass, centred like the lock screen)
// The whole screen is the glass (the panel draws it: NSGlassEffectView, or a material / solid colour as fallback); this view draws no
// background of its own, only type and buttons, in one centred block. Keys go through the panel, never through button focus.

/// What the buttons of the reminder do (nil in the preview pictures).
struct FullScreenActions {
    var join: (Int) -> Void     // Join (or Open Event) of row i
    var dismiss: () -> Void     // Dismiss (All)
    var snooze: () -> Void
    var openMenu: () -> Void
}

extension View {
    /// A button face on a capsule: real Liquid Glass on macOS 26+ (`glassEffect`, tinted with the accent for Join), a plain capsule
    /// before that and in the preview pictures (offscreen drawing cannot draw glass). The system `.glass` button styles are not used:
    /// in this borderless, non-activating panel they ignore the face's size (Join came out as a thin clipped strip, 3 Dec 2026).
    @ViewBuilder func capsuleFace(prominent: Bool, imitate: Bool, dark: Bool) -> some View {
        let fill: Color = prominent ? .accentColor : (dark ? Color.white.opacity(0.16) : Color.white.opacity(0.55))
        let edge = Capsule().strokeBorder(Color.white.opacity(prominent ? 0.25 : (dark ? 0.22 : 0.6)), lineWidth: 1)
        if !imitate, #available(macOS 26, *) {
            if prominent { self.glassEffect(.regular.tint(.accentColor).interactive(), in: Capsule()) }
            else { self.glassEffect(.regular.interactive(), in: Capsule()) }
        } else {
            self.background(Capsule().fill(fill)).overlay(edge).contentShape(Capsule())
        }
    }
}

struct FullScreenGlassB: View {
    /// Preview pictures only: offscreen drawing cannot draw the system glass button, so a capsule imitates it (the app never sets this).
    nonisolated(unsafe) static var imitateButtons = false
    @Environment(\.colorScheme) var scheme
    var card: FullCard
    var screenWidth: CGFloat
    var screenHeight: CGFloat = 982
    var actions: FullScreenActions? = nil
    /// Scale: by the screen's width and height together, so an ultrawide screen (3440 x 1440) does not grow the type past its height.
    var f: CGFloat { max(1, min(screenWidth / 1512, screenHeight / 982)) }
    var total: Int { card.rows.count + card.more }
    var titleColor: Color { scheme == .dark ? .white : Color(white: 0.08) }
    func soft(_ o: Double = 0.68) -> Color { scheme == .dark ? Color.white.opacity(o) : Color(white: 0.08).opacity(o) }

    static func startTime(_ r: ReminderRow) -> String {
        let t = r.timeText
        for sep in [" – ", " - ", "–", "-"] { if let range = t.range(of: sep) { return String(t[..<range.lowerBound]).trimmingCharacters(in: .whitespaces) } }
        return t
    }
    static func endTime(_ r: ReminderRow) -> String? {
        let t = r.timeText
        for sep in [" – ", " - ", "–", "-"] { if let range = t.range(of: sep) { return String(t[range.upperBound...]).trimmingCharacters(in: .whitespaces) } }
        return nil
    }
    static func detailText(_ r: ReminderRow) -> String {
        [endTime(r).map { "Until \($0)" } ?? "", r.calendar, r.account].filter { !$0.isEmpty }.joined(separator: " · ")
    }
    static func pillText(_ r: ReminderRow) -> String {
        r.pill == "now" || r.pill.isEmpty ? "Starting now" : r.pill.prefix(1).uppercased() + r.pill.dropFirst()
    }
    var smallLine: String { total > 1 ? "\(total) meetings starting now" : (card.rows.first.map(Self.pillText) ?? "") }
    /// The key line: "Return to join · Esc to dismiss · S to snooze". The verb of each key follows its own row (a row without a call link
    /// opens the event), so mixed rows read "Return to open · 2 to join".
    var hint: String {
        let keys = ["Return", "2", "3"]
        let verbs = card.rows.prefix(3).map { $0.service == nil ? "open" : "join" }
        var join: String
        if Set(verbs).count <= 1 {
            let k = Array(keys.prefix(verbs.count))
            let list = k.count <= 1 ? (k.first ?? "Return") : k.dropLast().joined(separator: ", ") + " or " + k.last!
            join = "\(list) to \(verbs.first ?? "join")"
        } else {
            join = zip(keys, verbs).map { "\($0) to \($1)" }.joined(separator: " · ")
        }
        var parts = [join, "Esc to dismiss"]
        if card.canSnooze { parts.append("S to snooze") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(spacing: 0) {
            if let first = card.rows.first {
                Text(Self.startTime(first)).font(.system(size: (card.rows.count > 1 ? 84 : 128) * f, weight: .thin)).monospacedDigit().foregroundColor(titleColor)
                Text(smallLine).font(.system(size: 22 * f, weight: .medium)).foregroundColor(soft()).padding(.top, 2 * f)
            }
            if card.rows.count == 1, let m = card.rows.first {
                Text(m.title).font(.system(size: 60 * f, weight: .semibold)).foregroundColor(titleColor).multilineTextAlignment(.center)
                    .lineLimit(2).minimumScaleFactor(0.6).fixedSize(horizontal: false, vertical: true).padding(.top, 34 * f)
                detail(m, size: 24 * f).padding(.top, 16 * f)
            } else {
                VStack(spacing: 18 * f) {
                    ForEach(Array(card.rows.enumerated()), id: \.offset) { i, m in
                        VStack(spacing: 6 * f) {
                            Text(m.title).font(.system(size: 44 * f, weight: .semibold)).foregroundColor(titleColor).lineLimit(1).minimumScaleFactor(0.5)
                            detail(m, size: 20 * f)
                            join(m, index: i).padding(.top, 8 * f)
                        }
                    }
                }.padding(.top, 24 * f)
            }
            HStack(spacing: 14 * f) {
                if card.rows.count == 1, let m = card.rows.first { join(m, index: 0) }
                if card.canSnooze { quiet("Snooze 1 minute", actions?.snooze) }
                quiet(total > 1 ? "Dismiss All" : "Dismiss", actions?.dismiss)
            }.padding(.top, (card.rows.count > 1 ? 28 : 40) * f)
            Text(hint).font(.system(size: 13 * f)).foregroundColor(soft(0.72)).padding(.top, 14 * f)
            if card.more > 0 { Text("+\(card.more) more after Dismiss").font(.system(size: 15 * f)).foregroundColor(soft(0.6)).padding(.top, 10 * f) }
        }
        .frame(width: screenWidth * 0.72).frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(total > 1 ? "\(total) meetings starting now" : "Meeting starting now: \(card.rows.first?.title ?? "")")
    }

    func detail(_ m: ReminderRow, size: CGFloat) -> some View {
        HStack(spacing: 10 * f) {
            Circle().fill(Color(hex: m.colorHex)).frame(width: size * 0.4, height: size * 0.4)
            Text(Self.detailText(m)).font(.system(size: size)).foregroundColor(soft()).lineLimit(1)
        }
    }

    /// Only the first Join is prominent; the others are quiet glass with an accent label.
    func join(_ m: ReminderRow, index i: Int) -> some View {
        let name = m.service.map { "Join \($0)" } ?? "Open Event"
        let prominent = i == 0
        return Button(action: { actions?.join(i) }) {
            HStack(spacing: 9 * f) {
                Image(systemName: m.service == nil ? "calendar" : "video.fill").font(.system(size: 18 * f, weight: .semibold))
                Text(name).font(.system(size: 18 * f, weight: .semibold))
            }
            .foregroundColor(prominent ? .white : accentLabel)
            .padding(.horizontal, 26 * f).frame(minWidth: 240 * f, minHeight: 46 * f)
            .capsuleFace(prominent: prominent, imitate: Self.imitateButtons, dark: scheme == .dark)
        }
        .buttonStyle(.plain).focusable(false).accessibilityLabel(name)
    }
    /// The accent as a label on quiet glass: lifted toward white in dark mode, where the plain accent is too dim on the material.
    var accentLabel: Color { scheme == .dark ? Color(nsColor: NSColor.controlAccentColor.blended(withFraction: 0.5, of: .white) ?? .white) : .accentColor }

    /// Snooze and Dismiss: the same quiet glass pill.
    func quiet(_ title: String, _ action: (() -> Void)?) -> some View {
        Button(action: { action?() }) {
            Text(title).font(.system(size: 15 * f, weight: .medium)).foregroundColor(titleColor)
                .padding(.horizontal, 20 * f).frame(minHeight: 36 * f)
                .capsuleFace(prominent: false, imitate: Self.imitateButtons, dark: scheme == .dark)
        }
        .buttonStyle(.plain).focusable(false).accessibilityLabel(title)
    }
}
