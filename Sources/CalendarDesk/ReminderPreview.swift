import Cocoa
import SwiftUI

// MARK: - Design preview (early look only)
// `CalendarDesk --reminder-preview <folder>` draws the proposed reminder notice, menu bar signal, full-screen reminder and the
// Settings & More sections into PNG files, light and dark, with made-up meetings. Nothing here is wired into the running app:
// it is the picture of docs/spec-reminders-accounts.md, made from real SwiftUI and AppKit views so the build can reuse them.
// Offscreen drawing cannot blur what is behind a window, so the system material is shown as its tint over a sample wallpaper;
// the real notice uses NSVisualEffectView (.popover material, .behindWindow blending).

enum PreviewData {
    struct Meeting {
        var title: String; var time: String; var account: String; var calendar: String; var color: String; var call: String?
        /// The row the real views draw (the same `ReminderRow` the planner makes).
        func row(_ pill: String, urgent: Bool = false) -> ReminderRow {
            ReminderRow(key: title, title: title, timeText: time, calendar: calendar, account: account, colorHex: color, service: call, pill: pill, urgent: urgent)
        }
    }
    static let design = Meeting(title: "Design review: reminders", time: "10:00 – 10:30", account: "work@example.com", calendar: "Work", color: "#4085F5", call: "Google Meet")
    static let sync = Meeting(title: "Weekly sync with Acme", time: "10:00 – 11:00", account: "me@example.com", calendar: "Personal", color: "#33B373", call: "Zoom")
    static let noCall = Meeting(title: "Coffee with Lan", time: "15:00 – 15:30", account: "me@example.com", calendar: "Personal", color: "#33B373", call: nil)
    static let long = Meeting(title: "Quarterly planning and roadmap review with the whole product and design team", time: "10:00 – 11:30", account: "work@example.com", calendar: "Work", color: "#4085F5", call: "Google Meet")
    static let third = Meeting(title: "1:1 with Sam", time: "10:00 – 10:30", account: "work@example.com", calendar: "Work", color: "#9B59D0", call: "Zoom")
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

/// The full-screen reminder as it looks on a screen of this size: a made-up desktop seen through the glass (see GlassBackdrop).
struct FullScreenReminder: View {
    @Environment(\.colorScheme) var scheme
    var card: FullCard
    var size: CGSize
    var body: some View {
        ZStack {
            GlassBackdrop(scheme: scheme, wallpaper: "Sonoma.heic", size: size)
            FullScreenGlassB(card: card, screenWidth: size.width, screenHeight: size.height)
        }
        .frame(width: size.width, height: size.height)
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
    var rows: [ReminderRow]
    var more = 0
    var bar = "Design review in 2m"
    var clock = "09:58"
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Wallpaper(scheme: scheme)
            VStack(alignment: .trailing, spacing: 0) {
                MenuBarFrame(phase: bar.contains("now") ? .now : .normal, text: bar, clock: clock)
                ReminderNotice(rows: rows, more: more).padding(.top, 10).padding(.trailing, 14)
            }
        }
        .frame(width: 520, height: rows.count == 1 && more == 0 ? 170 : (rows.count == 2 ? 250 : 340))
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

    /// The real section (the same controls as Settings & More), at its defaults, not saved anywhere.
    static func reminders() -> NSView { ReminderSettingsPane(settings: ReminderSettings(), persist: false).view() }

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
            let d = PreviewData.design, y = PreviewData.sync
            png(host(NoticeInPlace(rows: [d.row("in 2 min")]), dark: dark), dir.appendingPathComponent("notice-\(sfx).png"), dark: dark)
            png(host(NoticeInPlace(rows: [d.row("now", urgent: true), y.row("now", urgent: true)], bar: "Design review +1 · now", clock: "10:00"), dark: dark), dir.appendingPathComponent("notice-two-at-once-\(sfx).png"), dark: dark)
            png(host(NoticeInPlace(rows: [PreviewData.noCall.row("in 5 min")], bar: "Coffee with Lan in 5m", clock: "14:55"), dark: dark), dir.appendingPathComponent("notice-no-call-\(sfx).png"), dark: dark)
            png(host(NoticeInPlace(rows: [d.row("now", urgent: true), y.row("now", urgent: true), PreviewData.third.row("now", urgent: true)], more: 2, bar: "Design review +4 · now", clock: "10:00"), dark: dark), dir.appendingPathComponent("notice-more-\(sfx).png"), dark: dark)
            let frames: [(MenuBarFrame.Phase, String, String)] = [
                (.normal, "Design review in 2m", "09:58  2 min before: still"), (.pulseLow, "Design review in 1m", "09:59  1 min: soft glow, dim"),
                (.pulseHigh, "Design review in 1m", "09:59  1 min: soft glow, bright"), (.now, "Design review · now", "10:00  start: red, dim"),
                (.nowHigh, "Design review · now", "10:00  start: red, bright (60 s)"), (.nowHigh, "Design review · now", "10:01  then steady red until click"), (.after, "▸ Design review · 30m left", "10:00  after click: usual title"),
                (.pulseHigh, "Design review in 1m", "09:59  1 min, during another call"), (.now, "Design review +1 · now", "10:00  two start together"), (.reduced, "Design review in 1m", "09:59  Reduce Motion: steady"), (.nowReduced, "Design review · now", "10:00  Reduce Motion: steady red")]
            let strip = VStack(spacing: 6) { ForEach(Array(frames.enumerated()), id: \.offset) { _, f in
                HStack(spacing: 10) { Text(f.2).font(.system(size: 11, design: .monospaced)).foregroundColor(.secondary).frame(width: 230, alignment: .leading)
                    MenuBarFrame(phase: f.0, text: f.1, clock: String(f.2.prefix(5))) } } }.padding(12).background(dark ? Color(white: 0.08) : Color.white)
            png(host(strip, dark: dark), dir.appendingPathComponent("menubar-frames-\(sfx).png"), dark: dark)
            // full screen at two realistic screen sizes (a MacBook and a 1080p display): one meeting, a long title, two meetings, three and more
            for size in [CGSize(width: 1512, height: 982), CGSize(width: 1920, height: 1080)] {
                let w = Int(size.width)
                png(host(FullScreenReminder(card: FullCard(rows: [d.row("now", urgent: true)], more: 0, canSnooze: true), size: size), dark: dark), dir.appendingPathComponent("fullscreen-\(w)-\(sfx).png"), dark: dark)
                png(host(FullScreenReminder(card: FullCard(rows: [PreviewData.long.row("now", urgent: true)], more: 0, canSnooze: true), size: size), dark: dark), dir.appendingPathComponent("fullscreen-long-title-\(w)-\(sfx).png"), dark: dark)
                png(host(FullScreenReminder(card: FullCard(rows: [d.row("now"), y.row("now")], more: 0, canSnooze: true), size: size), dark: dark), dir.appendingPathComponent("fullscreen-two-at-once-\(w)-\(sfx).png"), dark: dark)
                png(host(FullScreenReminder(card: FullCard(rows: [d.row("now"), y.row("now"), PreviewData.third.row("now")], more: 2, canSnooze: false), size: size), dark: dark), dir.appendingPathComponent("fullscreen-more-\(w)-\(sfx).png"), dark: dark)
            }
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
                VStack(alignment: .leading, spacing: 6) { cap("3 · Full screen at the start (ours, light)"); img("fullscreen-1512-light.png", 470) }
                VStack(alignment: .leading, spacing: 6) { cap("Two at once (dark): a Join each"); img("fullscreen-two-at-once-1512-dark.png", 470) }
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
            .init(time: "10:00", title: "Design review: reminders", who: "work@example.com", color: .blue, join: true),
            .init(time: "11:00", title: "Client kickoff", who: "work@example.org", color: .purple, join: true)])
        for dark in [false, true] {
            NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let sfx = dark ? "dark" : "light"
            png(host(a.background(Wallpaper(scheme: dark ? .dark : .light)), dark: dark), dir.appendingPathComponent("menu-two-accounts-\(sfx).png"), dark: dark)
            png(host(same.background(Wallpaper(scheme: dark ? .dark : .light)), dark: dark), dir.appendingPathComponent("menu-same-short-name-\(sfx).png"), dark: dark)
        }
    }
}

// MARK: - Glass preview pictures (--reminder-glass-preview)

/// A made-up desktop seen through the glass: a real system wallpaper, two made-up app windows, blurred, and a light tint.
/// The blur is done on a rendered bitmap (CoreImage): SwiftUI's own blur does not show in offscreen drawing.
struct GlassBackdrop: View {
    var scheme: ColorScheme
    var wallpaper: String        // file name in /System/Library/Desktop Pictures
    var size: CGSize
    static func image(_ name: String) -> NSImage? { NSImage(contentsOfFile: "/System/Library/Desktop Pictures/\(name)") }
    @MainActor var scene: some View {
        let dark = scheme == .dark
        return ZStack {
            if let img = GlassBackdrop.image(wallpaper) {
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fill).frame(width: size.width, height: size.height).clipped()
            } else { Wallpaper(scheme: scheme) }
            ZStack(alignment: .topLeading) {
                FakeWindow(dark: dark, sidebar: true).frame(width: 760, height: 520).offset(x: 90, y: 110)
                FakeWindow(dark: dark, sidebar: false).frame(width: 640, height: 440).offset(x: size.width - 700, y: 330)
            }.frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .frame(width: size.width, height: size.height).environment(\.colorScheme, scheme)
    }
    @MainActor var blurred: NSImage? {
        let r = ImageRenderer(content: scene); r.scale = 1
        guard let cg = r.cgImage else { return nil }
        let ci = CIImage(cgImage: cg)
        guard let f = CIFilter(name: "CIGaussianBlur") else { return nil }
        f.setValue(ci.clampedToExtent(), forKey: kCIInputImageKey); f.setValue(30, forKey: kCIInputRadiusKey)
        guard let out = f.outputImage?.cropped(to: ci.extent), let res = CIContext().createCGImage(out, from: ci.extent) else { return nil }
        return NSImage(cgImage: res, size: size)
    }
    @MainActor var body: some View {
        let dark = scheme == .dark
        ZStack {
            if let b = blurred { Image(nsImage: b).resizable().frame(width: size.width, height: size.height) } else { Wallpaper(scheme: scheme) }
            (dark ? Color.black.opacity(0.30) : Color.white.opacity(0.35))
        }.frame(width: size.width, height: size.height).clipped()
    }
}

struct FakeWindow: View {
    var dark: Bool; var sidebar: Bool
    var body: some View {
        let bg = dark ? Color(white: 0.16) : Color(white: 0.97)
        let line = dark ? Color.white.opacity(0.28) : Color.black.opacity(0.18)
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Circle().fill(Color.red).frame(width: 12, height: 12); Circle().fill(Color.yellow).frame(width: 12, height: 12); Circle().fill(Color.green).frame(width: 12, height: 12)
                Spacer()
            }.padding(.horizontal, 14).frame(height: 40).background(dark ? Color(white: 0.22) : Color(white: 0.90))
            HStack(spacing: 0) {
                if sidebar {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(0..<8, id: \.self) { i in RoundedRectangle(cornerRadius: 3).fill(line).frame(width: CGFloat(80 + (i * 17) % 50), height: 10) }
                        Spacer()
                    }.padding(18).frame(width: 190).background(dark ? Color(white: 0.12) : Color(white: 0.92))
                }
                VStack(alignment: .leading, spacing: 12) {
                    RoundedRectangle(cornerRadius: 4).fill(dark ? Color.white.opacity(0.6) : Color.black.opacity(0.55)).frame(width: 260, height: 20).padding(.bottom, 8)
                    ForEach(0..<14, id: \.self) { i in RoundedRectangle(cornerRadius: 3).fill(line).frame(width: CGFloat(200 + (i * 53) % 330), height: 9) }
                    Spacer()
                }.padding(26).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(bg).clipShape(RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black.opacity(0.3), radius: 20, y: 8)
    }
}

struct GlassReminderPicture: View {
    @Environment(\.colorScheme) var scheme
    var card: FullCard
    var wallpaper: String
    var size: CGSize
    var body: some View {
        ZStack {
            GlassBackdrop(scheme: scheme, wallpaper: wallpaper, size: size)
            FullScreenGlassB(card: card, screenWidth: size.width, screenHeight: size.height)
        }.frame(width: size.width, height: size.height)
    }
}

extension ReminderPreview {
    static func glassRun(_ folder: String) {
        _ = NSApplication.shared
        FullScreenGlassB.imitateButtons = true
        let dir = URL(fileURLWithPath: folder); try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let size = CGSize(width: 1512, height: 982)
        let d = PreviewData.design, y = PreviewData.sync
        let one = FullCard(rows: [d.row("now", urgent: true)], more: 0, canSnooze: true)
        let two = FullCard(rows: [d.row("now"), y.row("now")], more: 0, canSnooze: true)
        let long = FullCard(rows: [PreviewData.long.row("now", urgent: true)], more: 0, canSnooze: true)
        let three = FullCard(rows: [d.row("now"), y.row("now"), PreviewData.third.row("now")], more: 2, canSnooze: false)
        for dark in [false, true] {
            let sfx = dark ? "dark" : "light"
            NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            func out(_ name: String, _ card: FullCard, _ wp: String) {
                png(host(GlassReminderPicture(card: card, wallpaper: wp, size: size), dark: dark), dir.appendingPathComponent("glass-B-\(name)-\(sfx).png"), dark: dark)
            }
            out("busy", one, "Sonoma.heic"); out("pale", one, "iMac Silver.heic")
            out("two", two, "Sonoma.heic"); out("long", long, "Sonoma.heic"); out("more", three, "Sonoma.heic")
            // the smallest common screen (a 13-inch MacBook Air at its default 1280 x 800): three meetings and "+2 more" must fit
            let small = CGSize(width: 1280, height: 800)
            png(host(GlassReminderPicture(card: three, wallpaper: "Sonoma.heic", size: small), dark: dark), dir.appendingPathComponent("glass-B-more-1280-\(sfx).png"), dark: dark)
        }
    }
}
