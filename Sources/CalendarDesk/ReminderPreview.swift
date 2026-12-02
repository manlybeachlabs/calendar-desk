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
                row(m, first: i == 0, single: meetings.count == 1)
            }
            if meetings.count > 1 {
                Divider().padding(.vertical, 8)
                HStack { Text("Join closes only its own row").font(.system(size: 11)).foregroundColor(.secondary); Spacer(); PillButton(title: "Dismiss All") }
            }
        }
        .padding(12)
        .frame(width: 360, alignment: .leading)
        .modifier(MaterialCard(radius: 16))
    }
    func row(_ m: PreviewData.Meeting, first: Bool, single: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(m.color).frame(width: 4, height: 38).padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(m.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 4)
                    do {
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
                    if single { PillButton(title: "Dismiss") }
                }.padding(.top, 5)
            }
        }
    }
}

/// REQ-REM-BAR: the menu bar strip with the Calendar Desk item, one frame of the signal.
struct MenuBarFrame: View {
    enum Phase { case normal, pulseLow, pulseHigh, now, nowHigh, after, reduced, nowReduced }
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
    var fg: Color { (phase == .now || phase == .nowHigh || phase == .nowReduced) ? .white : .primary }
    var fill: Color {
        switch phase {
        case .normal, .after: return .clear
        case .pulseLow: return Color.accentColor.opacity(0.12)
        case .pulseHigh: return Color.accentColor.opacity(0.32)
        case .now: return Color.red.opacity(0.78)
        case .nowHigh, .nowReduced: return Color.red
        case .reduced: return Color.accentColor.opacity(0.22)
        }
    }
    var stroke: Color { phase == .reduced ? Color.accentColor.opacity(0.7) : .clear }
}

/// REQ-REM-FULL: the full-screen reminder.
struct FullScreenReminder: View {
    @Environment(\.colorScheme) var scheme
    var meetings: [PreviewData.Meeting]
    var body: some View {
        ZStack {
            Wallpaper(scheme: scheme)
            Color.black.opacity(scheme == .dark ? 0.62 : 0.40)   // over the blurred desktop in the app
            VStack(spacing: 18) {
                HStack(spacing: 8) {
                    Circle().fill(Color.red).frame(width: 10, height: 10)
                    Text(meetings.count > 1 ? "\(meetings.count) MEETINGS STARTING NOW" : "STARTING NOW").font(.system(size: 13, weight: .semibold)).tracking(1.2).foregroundColor(.secondary)
                }
                if meetings.count == 1, let m = meetings.first {
                    Text(m.title).font(.system(size: 40, weight: .bold)).multilineTextAlignment(.center).lineLimit(2)
                    detail(m)
                    HStack(spacing: 12) {
                        join(m, key: "↩")
                        PillButton(title: "Dismiss", key: "esc", big: true)
                    }.padding(.top, 10)
                } else {
                    VStack(spacing: 14) {
                        ForEach(Array(meetings.prefix(3).enumerated()), id: \.offset) { i, m in
                            HStack(spacing: 14) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(m.title).font(.system(size: 24, weight: .bold)).lineLimit(1)
                                    detail(m)
                                }
                                Spacer()
                                join(m, key: i == 0 ? "↩" : "\(i + 1)", big: false)
                            }
                        }
                    }
                    PillButton(title: "Dismiss All", key: "esc", big: true).padding(.top, 6)
                }
                HStack(spacing: 6) {
                    Image(systemName: "moon.zzz").font(.system(size: 12))
                    Text("Snooze 1 minute").font(.system(size: 13, weight: .medium))
                    Text("S").font(.system(size: 10, weight: .medium)).padding(.horizontal, 5).padding(.vertical, 1)
                        .background(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.primary.opacity(0.35), lineWidth: 0.7))
                }.foregroundColor(.secondary).padding(.horizontal, 10).padding(.vertical, 4)
            }
            .padding(48)
            .frame(width: 640)
            .modifier(MaterialCard(radius: 26))
        }
        .frame(width: 1280, height: 800)
    }
    func detail(_ m: PreviewData.Meeting) -> some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2).fill(m.color).frame(width: 4, height: 16)
            Text("\(m.time) · \(m.calendar) · \(m.account)").font(.system(size: 15)).foregroundColor(.secondary)
        }
    }
    @ViewBuilder func join(_ m: PreviewData.Meeting, key: String, big: Bool = true) -> some View {
        if let c = m.call { PillButton(title: "Join \(c)", symbol: "video.fill", prominent: true, key: key, big: big) }
        else { PillButton(title: "Open Event", symbol: "calendar", prominent: true, key: key, big: big) }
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
        let fullHelp = indent(small("A full-screen reminder you cannot miss, with Join (Return), Dismiss (Esc) and Snooze (S)."))
        let micBox = indent(check("Not while my microphone is in use (show the notice instead)", true))
        let sound = NSPopUpButton(frame: .zero, pullsDown: false); sound.addItems(withTitles: ["No sound", "Glass", "Ping", "Tink"]); sound.selectItem(at: 0)
        let soundRow = row([label("Sound", size: 13), sound])
        let focus = small("Reminders are Calendar Desk’s own windows, so they show during Focus and Do Not Disturb. Dismiss ends every reminder for that meeting.")
        let s = NSStackView(views: [head("Reminders"), whenRow, bar, barHelp, full, fullHelp, micBox, soundRow, focus])
        s.orientation = .vertical; s.alignment = .leading; s.spacing = 8
        s.setCustomSpacing(2, after: bar); s.setCustomSpacing(2, after: full)
        return s
    }

    static func calendars() -> NSView {
        func account(_ email: String, _ cals: [(String, NSColor, Bool)], primary: Bool) -> NSView {
            let name = label(email, size: 12, weight: .medium); name.alignment = .left
            let tag = small("Signed in")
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
        let box = NSView(); box.wantsLayer = true
        NSAppearance.currentDrawing().performAsCurrentDrawingAppearance { box.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor }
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
            NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)   // AppKit colours resolve against it
            png(host(NoticeInPlace(notice: ReminderNotice(meetings: [PreviewData.design], countdown: "in 2 min")), dark: dark), dir.appendingPathComponent("notice-\(sfx).png"), dark: dark)
            png(host(NoticeInPlace(notice: ReminderNotice(meetings: [PreviewData.design, PreviewData.sync], countdown: "now", urgent: true), bar: "Design review · now", clock: "10:00"), dark: dark), dir.appendingPathComponent("notice-two-at-once-\(sfx).png"), dark: dark)
            png(host(NoticeInPlace(notice: ReminderNotice(meetings: [PreviewData.noCall], countdown: "in 5 min"), bar: "Coffee with Lan in 5m", clock: "14:55"), dark: dark), dir.appendingPathComponent("notice-no-call-\(sfx).png"), dark: dark)
            let frames: [(MenuBarFrame.Phase, String, String)] = [
                (.normal, "Design review in 2m", "09:58  2 min before: still"), (.pulseLow, "Design review in 1m", "09:59  1 min: soft glow, dim"),
                (.pulseHigh, "Design review in 1m", "09:59  1 min: soft glow, bright"), (.now, "Design review · now", "10:00  start: red, dim"),
                (.nowHigh, "Design review · now", "10:00  start: red, bright (60 s)"), (.nowHigh, "Design review · now", "10:01  then steady red until click"), (.after, "▸ Design review · 30m left", "10:00  after click: usual title"),
                (.pulseHigh, "Design review in 1m", "09:59  1 min, during another call"), (.now, "Design review +1 · now", "10:00  two start together"), (.reduced, "Design review in 1m", "09:59  Reduce Motion: steady"), (.nowReduced, "Design review · now", "10:00  Reduce Motion: steady red")]
            let strip = VStack(spacing: 6) { ForEach(Array(frames.enumerated()), id: \.offset) { _, f in
                HStack(spacing: 10) { Text(f.2).font(.system(size: 11, design: .monospaced)).foregroundColor(.secondary).frame(width: 230, alignment: .leading)
                    MenuBarFrame(phase: f.0, text: f.1, clock: String(f.2.prefix(5))) } } }.padding(12).background(dark ? Color(white: 0.08) : Color.white)
            png(host(strip, dark: dark), dir.appendingPathComponent("menubar-frames-\(sfx).png"), dark: dark)
            png(host(FullScreenReminder(meetings: [PreviewData.design]), dark: dark), dir.appendingPathComponent("fullscreen-\(sfx).png"), dark: dark)
            png(host(FullScreenReminder(meetings: [PreviewData.design, PreviewData.sync]), dark: dark), dir.appendingPathComponent("fullscreen-two-at-once-\(sfx).png"), dark: dark)
            NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
                png(SettingsPreview.page(), dir.appendingPathComponent("settings-\(sfx).png"), dark: dark)
            }
        }
        menus(dir)
        sheet(folder)
    }
}

/// One sheet for the early look: every picture with a caption, ours next to the public In Your Face screenshot (reference/).
struct EarlyLookSheet: View {
    var dir: URL
    func img(_ name: String, _ w: CGFloat) -> some View {
        Group { if let i = NSImage(contentsOf: dir.appendingPathComponent(name)) { Image(nsImage: i).resizable().aspectRatio(contentMode: .fit).frame(width: w) } }
            .clipShape(RoundedRectangle(cornerRadius: 6))
    }
    func cap(_ t: String) -> some View { Text(t).font(.system(size: 13, weight: .medium)).foregroundColor(Color(white: 0.3)) }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Calendar Desk · reminders and accounts · early look (made-up meetings)").font(.system(size: 22, weight: .bold))
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) { cap("1 · Notice, 2 min before (light)"); img("notice-light.png", 470) }
                VStack(alignment: .leading, spacing: 6) { cap("Notice (dark)"); img("notice-dark.png", 470) }
                VStack(alignment: .leading, spacing: 6) { cap("Two meetings at once: one notice, a Join each"); img("notice-two-at-once-light.png", 470) }
            }
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) { cap("2 · Menu bar: glow at 1 min, red at the start, stops on click"); img("menubar-frames-light.png", 720) }
                VStack(alignment: .leading, spacing: 6) { cap("No call link: Open Event"); img("notice-no-call-dark.png", 470); cap("5 · Menu with two accounts: colour dot, account name"); img("menu-two-accounts-light.png", 300) }
                VStack(alignment: .leading, spacing: 6) { cap("4 · Settings & More (new part)"); img("settings-light.png", 230) }
            }
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) { cap("3 · Full screen at the start (ours, light)"); img("fullscreen-light.png", 470) }
                VStack(alignment: .leading, spacing: 6) { cap("Two at once (dark): a Join each"); img("fullscreen-two-at-once-dark.png", 470) }
                VStack(alignment: .leading, spacing: 6) { cap("In Your Face (public screenshot, setapp.com)"); img("reference/iyf-setapp-01.png", 470) }
            }
            Text("Notion Calendar: no public screenshot of its meeting notice was found, so it is not shown here (see the question in the card). Ours is the app’s own window, not a system notification.")
                .font(.system(size: 12)).foregroundColor(Color(white: 0.35))
        }
        .padding(28).frame(width: 1500, alignment: .leading).background(Color.white).environment(\.colorScheme, .light)
    }
}
extension ReminderPreview {
    static func sheet(_ folder: String) {
        _ = NSApplication.shared
        let dir = URL(fileURLWithPath: folder)
        NSApp.appearance = NSAppearance(named: .aqua)
        png(host(EarlyLookSheet(dir: dir), dark: false), dir.appendingPathComponent("early-look-side-by-side.png"), dark: false)
    }
}

/// REQ-ACC-07: the menu with two accounts (colour dot, short account name after the time).
struct TwoAccountMenu: View {
    @Environment(\.colorScheme) var scheme
    struct Row { var time: String; var title: String; var who: String; var color: Color; var join: Bool }
    var rows: [Row]
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Today · Wed 2 Dec").font(.system(size: 11, weight: .semibold)).foregroundColor(.secondary).padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 2)
            ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                HStack(spacing: 8) {
                    Circle().fill(r.color).frame(width: 8, height: 8)
                    Text(r.time).font(.system(size: 13)).monospacedDigit().foregroundColor(.secondary).frame(width: 44, alignment: .leading)
                    Text(r.title).font(.system(size: 13)).lineLimit(1)
                    Text(r.who).font(.system(size: 11)).foregroundColor(.secondary).lineLimit(1)
                    Spacer(minLength: 8)
                    if r.join { PillButton(title: "Join", symbol: "video.fill") }
                }
                .padding(.horizontal, 12).padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 5).fill(i == 0 ? Color.accentColor.opacity(0.0) : .clear))
            }
        }
        .padding(.vertical, 6).frame(width: 420, alignment: .leading)
        .modifier(MaterialCard(radius: 10))
        .padding(20)
    }
}
extension ReminderPreview {
    static func menus(_ dir: URL) {
        let a = TwoAccountMenu(rows: [
            .init(time: "10:00", title: "Design review: reminders", who: "work", color: .blue, join: true),
            .init(time: "10:00", title: "Weekly sync with Acme", who: "me", color: .green, join: true),
            .init(time: "15:00", title: "Coffee with Lan", who: "me", color: .green, join: false),
            .init(time: "16:00", title: "Family call", who: "me", color: .orange, join: true)])
        let same = TwoAccountMenu(rows: [
            .init(time: "10:00", title: "Design review: reminders", who: "work@acme.example", color: .blue, join: true),
            .init(time: "11:00", title: "Client kickoff", who: "work@client.example", color: .purple, join: true)])
        for dark in [false, true] {
            NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let sfx = dark ? "dark" : "light"
            png(host(a.background(Wallpaper(scheme: dark ? .dark : .light)), dark: dark), dir.appendingPathComponent("menu-two-accounts-\(sfx).png"), dark: dark)
            png(host(same.background(Wallpaper(scheme: dark ? .dark : .light)), dark: dark), dir.appendingPathComponent("menu-same-short-name-\(sfx).png"), dark: dark)
        }
    }
}
