import Cocoa

// MARK: - The date icon of the Calendar app
// Draws today's weekday and day number as the icon of the Calendar app, the way Apple's Calendar does. Pure AppKit and
// CoreGraphics: no qlmanage, no Python, no developer tools. Calendar Desk refreshes it at midnight and when the Mac wakes up.
// ACCENT=<hex colour> changes the weekday colour (default a calm blue, try ACCENT=ff3b30 for red).

enum DateIcon {
    /// "THU", "3" for a date (English, so the icon does not depend on the Mac's language).
    static func parts(for date: Date) -> (weekday: String, day: String) {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE"; let wd = f.string(from: date).uppercased()
        f.dateFormat = "d"; let d = f.string(from: date)
        return (wd, d)
    }

    static func accentColor() -> NSColor {
        let hex = (ProcessInfo.processInfo.environment["ACCENT"] ?? "1a73e8").trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard hex.count == 6, let v = UInt32(hex, radix: 16) else { return NSColor(srgbRed: 0.10, green: 0.45, blue: 0.91, alpha: 1) }
        return NSColor(srgbRed: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
    }

    /// The 1024 x 1024 artwork: a white rounded tile with a soft shadow, the weekday in the accent colour and the day number.
    static func render(date: Date, size: Int = 1024) -> NSBitmapImageRep {
        let (wd, day) = parts(for: date)
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = NSSize(width: size, height: size)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return rep }
        NSGraphicsContext.current = ctx
        let s = CGFloat(size) / 1024
        let xf = NSAffineTransform(); xf.scale(by: s); xf.concat()

        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
        shadow.shadowOffset = NSSize(width: 0, height: -12)
        shadow.shadowBlurRadius = 28
        NSGraphicsContext.saveGraphicsState()
        shadow.set()
        NSColor.white.setFill()
        NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185).fill()
        NSGraphicsContext.restoreGraphicsState()

        func draw(_ text: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, kern: CGFloat, baseline: CGFloat) {
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .kern: kern]
            let str = NSAttributedString(string: text, attributes: attrs)
            let w = str.size().width - kern     // no trailing space after the last letter
            let descender = (attrs[.font] as! NSFont).descender   // negative: the text origin is the bottom of the line, not the baseline
            str.draw(at: NSPoint(x: 512 - w / 2, y: baseline + descender))
        }
        draw(wd, size: 150, weight: .bold, color: accentColor(), kern: 6, baseline: 1024 - 365)
        draw(day, size: 470, weight: .medium, color: NSColor(srgbRed: 0.125, green: 0.129, blue: 0.141, alpha: 1), kern: 0, baseline: 1024 - 800)
        return rep
    }

    private static func png(of image: NSBitmapImageRep, size: Int) -> Data? {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = NSSize(width: size, height: size)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: NSRect(x: 0, y: 0, width: size, height: size), from: .zero, operation: .copy, fraction: 1, respectFlipped: false, hints: nil)
        return rep.representation(using: .png, properties: [:])
    }

    /// An .icns file written by hand (type code + PNG data per size), so no `iconutil` is needed.
    static func icns(date: Date) -> Data? {
        let big = render(date: date)
        let entries: [(String, Int)] = [("icp4", 16), ("icp5", 32), ("ic11", 32), ("ic12", 64), ("ic07", 128), ("ic13", 256), ("ic08", 256), ("ic14", 512), ("ic09", 512), ("ic10", 1024)]
        var body = Data()
        func be32(_ v: Int) -> Data { var x = UInt32(v).bigEndian; return Data(bytes: &x, count: 4) }
        for (type, px) in entries {
            guard let p = png(of: big, size: px) else { return nil }
            body.append(Data(type.utf8)); body.append(be32(p.count + 8)); body.append(p)
        }
        return Data("icns".utf8) + be32(body.count + 8) + body
    }

    /// Writes today's icon into the Calendar app and touches the app so Finder and the Dock notice. Returns a short message.
    @discardableResult
    static func updateCalendarAppIcon(date: Date = now()) throws -> String {
        guard let site = calendarSite() else { throw fail("No Calendar app found. Open Calendar Desk, Settings & About, Set up Google Calendar.") }
        let app = Config.appsDir.appendingPathComponent("\(site.name).app")
        let resources = app.appendingPathComponent("Contents/Resources")
        guard FileManager.default.fileExists(atPath: resources.path) else { throw fail("\(app.path) not found.") }
        guard let data = icns(date: date) else { throw fail("Could not draw the icon.") }
        try data.write(to: resources.appendingPathComponent("app.icns"), options: .atomic)
        // The same picture goes to the running app itself (see DockIcon.swift), so its Dock icon changes without a restart.
        if FileManager.default.fileExists(atPath: site.profile.path) { _ = try? DockIcon.install(profile: site.profile, icns: data) }
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: app.path)
        let (wd, day) = parts(for: date)
        return "Icon updated: \(wd) \(day)"
    }
}

/// Keeps the Calendar app's icon on today's date while Calendar Desk runs: at start, at midnight and when the Mac wakes up.
final class DateIconKeeper {
    private var lastDay = ""
    private var timer: Timer?

    func start() {
        refresh()
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.refresh() }
        scheduleMidnight()
    }

    private func scheduleMidnight() {
        timer?.invalidate()
        let cal = Calendar.current
        let tomorrow = cal.startOfDay(for: cal.date(byAdding: .day, value: 1, to: now())!).addingTimeInterval(60)   // 00:01
        timer = Timer(fire: tomorrow, interval: 0, repeats: false) { [weak self] _ in self?.refresh(); self?.scheduleMidnight() }
        RunLoop.main.add(timer!, forMode: .common)
    }

    /// True when the icon file was already written today: drawing it again would only cost memory.
    static func iconIsCurrent() -> Bool {
        guard let site = calendarSite() else { return false }
        if FileManager.default.fileExists(atPath: site.profile.path), !DockIcon.isCurrent(profile: site.profile, today: now()) { return false }
        let f = Config.appsDir.appendingPathComponent("\(site.name).app/Contents/Resources/app.icns")
        guard let m = (try? FileManager.default.attributesOfItem(atPath: f.path))?[.modificationDate] as? Date else { return false }
        return m >= Calendar.current.startOfDay(for: now())
    }

    func refresh() {
        let day = DateIcon.parts(for: now()).day + Calendar.current.startOfDay(for: now()).description
        guard day != lastDay else { return }
        if DateIconKeeper.iconIsCurrent() { lastDay = day; return }   // already today's icon (for example after a restart)
        DispatchQueue.global(qos: .utility).async {
            if (try? DateIcon.updateCalendarAppIcon()) != nil { DispatchQueue.main.async { self.lastDay = day } }   // silent when there is no Calendar app yet
        }
    }
}
