import Cocoa
import SwiftUI

// MARK: - Design preview (early look only)
// `CalendarDesk --reminder-preview <folder>` draws the proposed reminder notice, menu bar signal, full-screen reminder and the
// Settings & More sections into PNG files, light and dark, with made-up meetings. Nothing here is wired into the running app:
// it is the picture of docs/spec-reminders-accounts.md, made from real SwiftUI and AppKit views so the build can reuse them.
// Offscreen drawing cannot blur what is behind a window, so the system material is shown as its tint over a sample wallpaper;
// the real notice uses NSVisualEffectView (.popover material, .behindWindow blending).

enum PreviewData {
    struct Meeting { var title: String; var time: String; var account: String; var calendar: String; var color: Color; var call: String? }
    static let design = Meeting(title: "Design review: reminders", time: "10:00 – 10:30", account: "work@example.com", calendar: "Work",
                                color: Color(red: 0.25, green: 0.52, blue: 0.96), call: "Google Meet")
    static let sync = Meeting(title: "Weekly sync with Acme", time: "10:00 – 11:00", account: "me@example.com", calendar: "Personal",
                              color: Color(red: 0.2, green: 0.7, blue: 0.45), call: "Zoom")
    static let noCall = Meeting(title: "Coffee with Lan", time: "15:00 – 15:30", account: "me@example.com", calendar: "Personal",
                                color: Color(red: 0.2, green: 0.7, blue: 0.45), call: nil)
}

/// The tint of the system material, for the offscreen picture (light: .popover over a bright wallpaper; dark: over a dark one).
struct MaterialCard: ViewModifier {
    @Environment(\.colorScheme) var scheme
    var radius: CGFloat
    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(scheme == .dark ? Color(white: 0.17).opacity(0.86) : Color(white: 0.97).opacity(0.86)))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(scheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.08), lineWidth: 0.5))
            .shadow(color: .black.opacity(scheme == .dark ? 0.45 : 0.18), radius: 14, y: 6)
    }
}

/// Native-looking push buttons drawn as shapes (offscreen drawing does not paint AppKit-backed SwiftUI buttons).
struct PillButton: View {
    @Environment(\.colorScheme) var scheme
    var title: String; var symbol: String? = nil; var prominent = false; var key: String? = nil; var big = false
    var body: some View {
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
    }
}

/// REQ-REM-NOTICE: the small notice in the top-right corner.
struct ReminderNotice: View {
    var meetings: [PreviewData.Meeting]
    var countdown: String   // "in 2 min", "now", "started 3 min ago"
    var urgent = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(meetings.enumerated()), id: \.offset) { i, m in
                if i > 0 { Divider().padding(.leading, 26).padding(.vertical, 8) }
                row(m, first: i == 0)
            }
        }
        .padding(12)
        .frame(width: 360, alignment: .leading)
        .modifier(MaterialCard(radius: 16))
        .overlay(alignment: .topLeading) {   // the close button, as on macOS notifications (shown on hover)
            Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundColor(.secondary)
                .frame(width: 18, height: 18).background(Circle().fill(.background)).overlay(Circle().strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.5))
                .offset(x: -6, y: -6)
        }
    }
    func row(_ m: PreviewData.Meeting, first: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(m.color).frame(width: 4, height: 38).padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(m.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 4)
                    if first {
                        Text(countdown).font(.system(size: 11, weight: .semibold)).monospacedDigit()
                            .foregroundColor(urgent ? .white : .secondary)
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(Capsule().fill(urgent ? Color.red : Color.primary.opacity(0.08)))
                    }
                }
                Text("\(m.time) · \(m.calendar) · \(m.account)").font(.system(size: 11)).foregroundColor(.secondary).lineLimit(1)
                HStack(spacing: 6) {
                    if let c = m.call { PillButton(title: "Join", symbol: "video.fill", prominent: true); Text(c).font(.system(size: 11)).foregroundColor(.secondary) }
                    else { PillButton(title: "Open Event", symbol: "calendar"); Text("No call link").font(.system(size: 11)).foregroundColor(.secondary) }
                    Spacer()
                    if first { PillButton(title: "Dismiss") }
                }.padding(.top, 5)
            }
        }
    }
}

/// REQ-REM-BAR: the menu bar strip with the Calendar Desk item, one frame of the signal.
struct MenuBarFrame: View {
    enum Phase { case normal, pulseLow, pulseHigh, now, nowHigh, after, reduced }
    @Environment(\.colorScheme) var scheme
    var phase: Phase
    var text: String
    var clock = "09:58"
    var body: some View {
        HStack(spacing: 14) {
            Spacer()
            HStack(spacing: 5) {
                Image(nsImage: brandBarImage(description: nil)).renderingMode(.template).resizable().frame(width: 16, height: 16)
                Text(text).font(.system(size: 13)).monospacedDigit()
            }
            .foregroundColor(fg)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().fill(fill))
            .overlay(Capsule().strokeBorder(stroke, lineWidth: 1))
            Image(systemName: "wifi").font(.system(size: 13, weight: .medium))
            Image(systemName: "battery.75percent").font(.system(size: 15))
            Image(systemName: "switch.2").font(.system(size: 13))
            Text("Wed 2 Dec  \(clock)").font(.system(size: 13))
        }
        .foregroundColor(.primary)
        .padding(.horizontal, 12)
        .frame(width: 520, height: 26)
        .background(scheme == .dark ? Color(white: 0.12) : Color(white: 0.93))
    }
    var fg: Color { (phase == .now || phase == .nowHigh) ? .white : .primary }
    var fill: Color {
        switch phase {
        case .normal, .after: return .clear
        case .pulseLow: return Color.accentColor.opacity(0.12)
        case .pulseHigh: return Color.accentColor.opacity(0.32)
        case .now: return Color.red.opacity(0.78)
        case .nowHigh: return Color.red
        case .reduced: return Color.accentColor.opacity(0.22)
        }
    }
    var stroke: Color { phase == .reduced ? Color.accentColor.opacity(0.7) : .clear }
}

/// REQ-REM-FULL: the full-screen reminder.
struct FullScreenReminder: View {
    @Environment(\.colorScheme) var scheme
    var meeting: PreviewData.Meeting
    var others: Int = 0
    var body: some View {
        ZStack {
            Wallpaper(scheme: scheme)
            (scheme == .dark ? Color.black.opacity(0.62) : Color.white.opacity(0.55))
            VStack(spacing: 18) {
                HStack(spacing: 8) {
                    Circle().fill(Color.red).frame(width: 10, height: 10)
                    Text("STARTING NOW").font(.system(size: 13, weight: .semibold)).tracking(1.2).foregroundColor(.secondary)
                }
                Text(meeting.title).font(.system(size: 40, weight: .bold)).multilineTextAlignment(.center).lineLimit(2)
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 2).fill(meeting.color).frame(width: 4, height: 16)
                    Text("\(meeting.time) · \(meeting.calendar) · \(meeting.account)").font(.system(size: 15)).foregroundColor(.secondary)
                }
                HStack(spacing: 12) {
                    if let c = meeting.call { PillButton(title: "Join \(c)", symbol: "video.fill", prominent: true, key: "↩", big: true) }
                    else { PillButton(title: "Open Event", symbol: "calendar", prominent: true, key: "↩", big: true) }
                    PillButton(title: "Dismiss", key: "esc", big: true)
                }.padding(.top, 10)
                Text("Snooze 1 minute  ·  S").font(.system(size: 12, weight: .medium)).foregroundColor(.secondary)
                if others > 0 { Text("+\(others) more meeting starting now · see the menu bar").font(.system(size: 12)).foregroundColor(.secondary) }
            }
            .padding(48)
            .frame(width: 620)
            .modifier(MaterialCard(radius: 26))
        }
        .frame(width: 1280, height: 800)
    }
}

/// A made-up wallpaper so the picture shows the notice in place (no real screen is ever captured).
struct Wallpaper: View {
    var scheme: ColorScheme
    var body: some View {
        LinearGradient(colors: scheme == .dark ? [Color(red: 0.10, green: 0.12, blue: 0.22), Color(red: 0.22, green: 0.12, blue: 0.28)]
                                               : [Color(red: 0.62, green: 0.78, blue: 0.95), Color(red: 0.95, green: 0.80, blue: 0.70)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// The notice in place: a desktop corner, under the menu bar.
struct NoticeInPlace: View {
    @Environment(\.colorScheme) var scheme
    var notice: ReminderNotice
    var bar = "Design review in 2m"
    var clock = "09:58"
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Wallpaper(scheme: scheme)
            VStack(alignment: .trailing, spacing: 0) {
                MenuBarFrame(phase: bar.contains("now") ? .now : .normal, text: bar, clock: clock)
                notice.padding(.top, 10).padding(.trailing, 14)
            }
        }
        .frame(width: 520, height: notice.meetings.count > 1 ? 250 : 170)
    }
}

// MARK: - Settings & More sections (AppKit, as the real window is built)

enum SettingsPreview {
    static func check(_ t: String, _ on: Bool) -> NSButton { let b = NSButton(checkboxWithTitle: t, target: nil, action: nil); b.state = on ? .on : .off; return b }
    static func small(_ t: String) -> NSTextField { let l = label(t, size: 11, color: .secondaryLabelColor, wrap: true); l.alignment = .left; l.preferredMaxLayoutWidth = 380; return l }
    static func indent(_ v: NSView, _ left: CGFloat = 20) -> NSStackView { let s = NSStackView(views: [v]); s.edgeInsets = NSEdgeInsets(top: 0, left: left, bottom: 0, right: 0); return s }
    static func head(_ t: String) -> NSTextField { let l = label(t, size: 13, weight: .semibold); l.alignment = .left; return l }
    static func dot(_ c: NSColor) -> NSView {
        let v = NSView(); v.wantsLayer = true; v.layer?.backgroundColor = c.cgColor; v.layer?.cornerRadius = 4
        v.widthAnchor.constraint(equalToConstant: 8).isActive = true; v.heightAnchor.constraint(equalToConstant: 8).isActive = true; return v
    }
    static func row(_ views: [NSView], spacing: CGFloat = 8) -> NSStackView {
        let s = NSStackView(views: views); s.orientation = .horizontal; s.spacing = spacing; s.alignment = .centerY; return s
    }

    static func reminders() -> NSView {
        let when = NSPopUpButton(frame: .zero, pullsDown: false)
        when.addItems(withTitles: ["Off", "When it starts", "1 minute before", "2 minutes before", "5 minutes before", "10 minutes before"])
        when.selectItem(at: 3)
        let whenRow = row([label("Remind me", size: 13), when])
        let bar = check("Animate the menu bar 1 minute before and at the start", true)
        let barHelp = indent(small("Stops when you click the menu bar. Works even with the notice off."))
        let full = check("Cover the screen when a meeting starts", false)
        let fullHelp = indent(small("A full-screen reminder you cannot miss, with Join (Return) and Dismiss (Esc)."))
        let sound = NSPopUpButton(frame: .zero, pullsDown: false); sound.addItems(withTitles: ["No sound", "Glass", "Ping", "Tink"]); sound.selectItem(at: 0)
        let soundRow = row([label("Sound", size: 13), sound])
        let focus = small("Reminders are Calendar Desk's own windows: they show during Focus and Do Not Disturb, and are kept out of screen sharing.")
        let s = NSStackView(views: [head("Reminders"), whenRow, bar, barHelp, full, fullHelp, soundRow, focus])
        s.orientation = .vertical; s.alignment = .leading; s.spacing = 8
        s.setCustomSpacing(2, after: bar); s.setCustomSpacing(2, after: full)
        return s
    }

    static func calendars() -> NSView {
        func account(_ email: String, _ cals: [(String, NSColor, Bool)], primary: Bool) -> NSView {
            let name = label(email, size: 12, weight: .medium); name.alignment = .left
            let tag = small(primary ? "Signed in · account 1" : "Signed in · account 2")
            var views: [NSView] = [row([NSImageView(image: NSImage(systemSymbolName: "person.crop.circle", accessibilityDescription: nil)!), name, tag], spacing: 6)]
            for (t, c, on) in cals { views.append(indent(row([check("", on), dot(c), label(t, size: 13)], spacing: 4), 22)) }
            let s = NSStackView(views: views); s.orientation = .vertical; s.alignment = .leading; s.spacing = 4
            return s
        }
        let work = account("work@example.com", [("Work", .systemBlue, true), ("Team: Design", .systemPurple, true),
                                                 ("Holidays in Vietnam", .systemGreen, false)], primary: true)
        let me = account("me@example.com", [("Personal", .systemGreen, true), ("Family (shared)", .systemOrange, true),
                                             ("Birthdays", .systemTeal, false)], primary: false)
        let help = small("Ticked calendars show in the menu bar and get reminders. All-day events never remind.")
        let add = NSButton(title: "Add Google Account…", target: nil, action: nil); add.bezelStyle = .rounded
        let addHelp = small("Opens Google's own account chooser in the Calendar window. Calendar Desk finds the new account on its next read.")
        let s = NSStackView(views: [head("Calendars and Accounts"), help, work, me, add, addHelp])
        s.orientation = .vertical; s.alignment = .leading; s.spacing = 10; s.setCustomSpacing(4, after: add)
        return s
    }

    static func page() -> NSView {
        let rule1 = NSBox(); rule1.boxType = .separator
        let note = small("Settings & More, lower part. The header, Open at login and Live updates stay above, unchanged.")
        let stack = NSStackView(views: [note, rule1, reminders(), { let b = NSBox(); b.boxType = .separator; return b }(), calendars()])
        stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 14
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 28, bottom: 24, right: 28)
        for v in stack.arrangedSubviews where v is NSBox { v.widthAnchor.constraint(equalToConstant: 404).isActive = true }
        let box = NSView(); box.wantsLayer = true; box.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        stack.translatesAutoresizingMaskIntoConstraints = false; box.addSubview(stack)
        NSLayoutConstraint.activate([stack.leadingAnchor.constraint(equalTo: box.leadingAnchor), stack.topAnchor.constraint(equalTo: box.topAnchor),
                                     stack.trailingAnchor.constraint(equalTo: box.trailingAnchor), stack.bottomAnchor.constraint(equalTo: box.bottomAnchor),
                                     box.widthAnchor.constraint(equalToConstant: 460)])
        box.setFrameSize(NSSize(width: 460, height: stack.fittingSize.height)); box.layoutSubtreeIfNeeded()
        return box
    }
}

enum ReminderPreview {
    static func png(_ view: NSView, _ url: URL, dark: Bool) {
        view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let win = NSWindow(contentRect: NSRect(origin: .zero, size: view.fittingSize == .zero ? view.frame.size : view.fittingSize),
                           styleMask: .borderless, backing: .buffered, defer: false)
        win.appearance = view.appearance
        win.contentView = view
        view.layoutSubtreeIfNeeded(); view.display()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
        print(url.lastPathComponent, Int(view.bounds.width), "x", Int(view.bounds.height))
    }
    static func host<V: View>(_ v: V, dark: Bool) -> NSView {
        let h = NSHostingView(rootView: v.environment(\.colorScheme, dark ? .dark : .light))
        h.setFrameSize(h.fittingSize); return h
    }
    static func run(_ folder: String) {
        _ = NSApplication.shared
        let dir = URL(fileURLWithPath: folder); try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for dark in [false, true] {
            let sfx = dark ? "dark" : "light"
            png(host(NoticeInPlace(notice: ReminderNotice(meetings: [PreviewData.design], countdown: "in 2 min")), dark: dark), dir.appendingPathComponent("notice-\(sfx).png"), dark: dark)
            png(host(NoticeInPlace(notice: ReminderNotice(meetings: [PreviewData.design, PreviewData.sync], countdown: "now", urgent: true), bar: "Design review · now", clock: "10:00"), dark: dark), dir.appendingPathComponent("notice-two-at-once-\(sfx).png"), dark: dark)
            png(host(NoticeInPlace(notice: ReminderNotice(meetings: [PreviewData.noCall], countdown: "in 5 min"), bar: "Coffee with Lan in 5m", clock: "14:55"), dark: dark), dir.appendingPathComponent("notice-no-call-\(sfx).png"), dark: dark)
            let frames: [(MenuBarFrame.Phase, String, String)] = [
                (.normal, "Design review in 2m", "09:58  2 min before: still"), (.pulseLow, "Design review in 1m", "09:59  1 min: soft glow, dim"),
                (.pulseHigh, "Design review in 1m", "09:59  1 min: soft glow, bright"), (.now, "Design review · now", "10:00  start: red, dim"),
                (.nowHigh, "Design review · now", "10:00  start: red, bright"), (.after, "▸ Design review · 30m left", "10:00  after your click: still"),
                (.reduced, "Design review in 1m", "09:59  Reduce Motion: steady")]
            let strip = VStack(spacing: 6) { ForEach(Array(frames.enumerated()), id: \.offset) { _, f in
                HStack(spacing: 10) { Text(f.2).font(.system(size: 11, design: .monospaced)).foregroundColor(.secondary).frame(width: 230, alignment: .leading)
                    MenuBarFrame(phase: f.0, text: f.1, clock: String(f.2.prefix(5))) } } }.padding(12).background(dark ? Color(white: 0.08) : Color.white)
            png(host(strip, dark: dark), dir.appendingPathComponent("menubar-frames-\(sfx).png"), dark: dark)
            png(host(FullScreenReminder(meeting: PreviewData.design, others: 1), dark: dark), dir.appendingPathComponent("fullscreen-\(sfx).png"), dark: dark)
            png(SettingsPreview.page(), dir.appendingPathComponent("settings-\(sfx).png"), dark: dark)
        }
    }
}
