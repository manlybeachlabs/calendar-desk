import Cocoa
import CryptoKit

// MARK: - The date icon of the Calendar app
// Draws today's weekday and day number as the icon of the Calendar app: the tile of the app icon (assets/AppIcon.svg) with its coral
// band on top (two binder dots, the weekday in white), the day number in teal below and the small teal "next" chevron at the bottom
// right. It does not look like Apple's Calendar icon and uses none of Google's colours. Pure AppKit and CoreGraphics: no qlmanage,
// no Python, no developer tools. Calendar Desk refreshes it at midnight and when the Mac wakes up.
// CalendarDesk --date-icon-check prints the measurements the tests pin (band hue, colour distances, readability, PNG hashes).

enum DateIcon {
    /// "THU", "3" for a date (English, so the icon does not depend on the Mac's language).
    static func parts(for date: Date) -> (weekday: String, day: String) {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE"; let wd = f.string(from: date).uppercased()
        f.dateFormat = "d"; let d = f.string(from: date)
        return (wd, d)
    }

    // The colours of assets/AppIcon.svg (band gradient, tile gradient, "sea" teal).
    static let bandStart = NSColor(srgbRed: 1.0, green: 0x7a / 255.0, blue: 0x45 / 255.0, alpha: 1)    // #ff7a45
    static let bandEnd = NSColor(srgbRed: 1.0, green: 0x4d / 255.0, blue: 0x6d / 255.0, alpha: 1)      // #ff4d6d
    static let teal = NSColor(srgbRed: 0x0b / 255.0, green: 0x6e / 255.0, blue: 0x87 / 255.0, alpha: 1) // #0b6e87
    static let dayFontSize: CGFloat = 560    // the digits are 0.705 x this = 395 of the 824 high tile: 48 %

    /// The 1024 x 1024 artwork (the tile is 824 x 824 with a margin of 100, like the app icon).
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

        let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
        shadow.shadowOffset = NSSize(width: 0, height: -12)
        shadow.shadowBlurRadius = 28
        NSGraphicsContext.saveGraphicsState()
        shadow.set()
        NSColor.white.setFill()
        tile.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(starting: .white, ending: NSColor(srgbRed: 0xe9 / 255.0, green: 0xf1 / 255.0, blue: 0xf6 / 255.0, alpha: 1))?.draw(in: tile, angle: -90)

        // the coral band: the top 30 % of the tile (824 x 247), clipped by the tile's rounded corners
        NSGraphicsContext.saveGraphicsState()
        tile.addClip()
        NSGradient(starting: bandStart, ending: bandEnd)?.draw(in: NSRect(x: 100, y: 677, width: 824, height: 247), angle: 0)
        NSColor.white.withAlphaComponent(0.9).setFill()
        for x in [360.0, 664.0] { NSBezierPath(ovalIn: NSRect(x: x - 22, y: 1024 - 150 - 22, width: 44, height: 44)).fill() }
        NSGraphicsContext.restoreGraphicsState()

        func draw(_ text: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, kern: CGFloat, baseline: CGFloat) {
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .kern: kern]
            let str = NSAttributedString(string: text, attributes: attrs)
            let w = str.size().width - kern     // no trailing space after the last letter
            let descender = (attrs[.font] as! NSFont).descender   // negative: the text origin is the bottom of the line, not the baseline
            str.draw(at: NSPoint(x: 512 - w / 2, y: baseline + descender))
        }
        draw(wd, size: 150, weight: .bold, color: .white, kern: 6, baseline: 1024 - 312)
        draw(day, size: dayFontSize, weight: .medium, color: teal, kern: 0, baseline: 1024 - 780)

        // the small "next" chevron of the app icon, bottom right, below the digits (90 px tall plus its round ends)
        let chevron = NSBezierPath()
        chevron.move(to: NSPoint(x: 740, y: 1024 - 805)); chevron.line(to: NSPoint(x: 786, y: 1024 - 848)); chevron.line(to: NSPoint(x: 740, y: 1024 - 891))
        chevron.lineWidth = 28; chevron.lineCapStyle = .round; chevron.lineJoinStyle = .round
        teal.setStroke(); chevron.stroke()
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
        // Finder and the Dock cache the icon of a closed app by its file; setting it through NSWorkspace makes them show today's date.
        if let image = NSImage(data: data) { _ = NSWorkspace.shared.setIcon(image, forFile: app.path, options: []) }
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

// MARK: - CalendarDesk --date-icon-check
extension DateIcon {
    private static func srgbToLab(_ r: Double, _ g: Double, _ b: Double) -> (Double, Double, Double) {
        func lin(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let R = lin(r), G = lin(g), B = lin(b)
        let x = (0.4124564 * R + 0.3575761 * G + 0.1804375 * B) / 0.95047, y = 0.2126729 * R + 0.7151522 * G + 0.0721750 * B, z = (0.0193339 * R + 0.1191920 * G + 0.9503041 * B) / 1.08883
        func f(_ t: Double) -> Double { t > 0.008856 ? cbrt(t) : 7.787 * t + 16 / 116 }
        return (116 * f(y) - 16, 500 * (f(x) - f(y)), 200 * (f(y) - f(z)))
    }
    private static func hex(_ v: UInt32) -> (Double, Double, Double) { (Double((v >> 16) & 255) / 255, Double((v >> 8) & 255) / 255, Double(v & 255) / 255) }
    private static func deltaE(_ a: (Double, Double, Double), _ b: (Double, Double, Double)) -> Double {
        let p = srgbToLab(a.0, a.1, a.2), q = srgbToLab(b.0, b.1, b.2)
        return sqrt(pow(p.0 - q.0, 2) + pow(p.1 - q.1, 2) + pow(p.2 - q.2, 2))
    }
    private static func hue(_ c: (Double, Double, Double)) -> Double {
        let mx = max(c.0, c.1, c.2), mn = min(c.0, c.1, c.2), d = mx - mn
        if d == 0 { return 0 }
        var h = mx == c.0 ? (c.1 - c.2) / d : mx == c.1 ? 2 + (c.2 - c.0) / d : 4 + (c.0 - c.1) / d
        h *= 60; if h < 0 { h += 360 }
        return h
    }
    /// The two stops of the band gradient in assets/AppIcon.svg (read from the file when it is found, else the built-in colours).
    private static func appIconBandStops() -> (UInt32, UInt32, String) {
        let fallback: (UInt32, UInt32, String) = (0xff7a45, 0xff4d6d, "built-in colours")
        let dirs = [FileManager.default.currentDirectoryPath, URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().path + "/../.."]
        for d in dirs {
            guard let svg = try? String(contentsOfFile: d + "/assets/AppIcon.svg", encoding: .utf8),
                  let r = svg.range(of: "id=\"band\"") else { continue }
            let rest = String(svg[r.upperBound...].prefix(400))
            let stops = rest.components(separatedBy: "stop-color=\"#").dropFirst().prefix(2).compactMap { UInt32($0.prefix(6), radix: 16) }
            if stops.count == 2 { return (stops[0], stops[1], "assets/AppIcon.svg") }
        }
        return fallback
    }
    private static func pixels(_ rep: NSBitmapImageRep) -> (w: Int, at: (Int, Int) -> (Double, Double, Double, Double)) {
        let w = rep.pixelsWide, bpr = rep.bytesPerRow, spp = rep.samplesPerPixel
        let data = rep.bitmapData!
        return (w, { x, y in
            let o = y * bpr + x * spp
            let a = Double(data[o + 3]) / 255
            let un = a > 0 ? 1 / a : 1   // the bitmap may be premultiplied
            return (min(1, Double(data[o]) / 255 * un), min(1, Double(data[o + 1]) / 255 * un), min(1, Double(data[o + 2]) / 255 * un), a)
        })
    }
    private static func sha(_ d: Data?) -> String { d.map { SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined().prefix(16).description } ?? "none" }

    static func dateIconCheck() {
        var f = DateComponents(); f.year = 2026; f.month = 12; f.day = 17; f.hour = 12
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let date = cal.date(from: f)!    // a fixed date: Thursday 17 (two digits: the widest case)
        let big = render(date: date)
        let px = pixels(big)
        var ok = true
        func line(_ pass: Bool, _ text: String) { print((pass ? "ok   " : "FAIL ") + text); if !pass { ok = false } }

        // 1. the band hue matches the app icon's band (same place on the gradient), within 10 degrees
        let (s0, s1, src) = appIconBandStops()
        let x = 250, t = Double(x - 100) / 824
        let a = hex(s0), b = hex(s1)
        let ref = (a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t, a.2 + (b.2 - a.2) * t)
        let p = px.at(x, 280)
        let hIcon = hue((p.0, p.1, p.2)), hRef = hue(ref)
        var dh = abs(hIcon - hRef); if dh > 180 { dh = 360 - dh }
        line(dh <= 10, String(format: "band hue %.0f degrees, app icon band (%@) %.0f degrees, difference %.1f (limit 10)", hIcon, src, hRef, dh))

        // 2. no pixel (fully opaque) within delta E 5 of Google's blue #1A73E8 or red #FF3B30
        var seen = Set<UInt32>(); var minBlue = 999.0, minRed = 999.0
        for yy in 0..<1024 { for xx in 0..<1024 {
            let c = px.at(xx, yy); if c.3 < 0.999 { continue }
            let key = UInt32(c.0 * 255 + 0.5) << 16 | UInt32(c.1 * 255 + 0.5) << 8 | UInt32(c.2 * 255 + 0.5)
            if !seen.insert(key).inserted { continue }
            minBlue = min(minBlue, deltaE((c.0, c.1, c.2), hex(0x1a73e8))); minRed = min(minRed, deltaE((c.0, c.1, c.2), hex(0xff3b30)))
        } }
        line(minBlue > 5, String(format: "nearest pixel to Google blue #1A73E8: delta E %.1f (must be above 5)", minBlue))
        line(minRed > 5, String(format: "nearest pixel to red #FF3B30: delta E %.1f (must be above 5)", minRed))

        // 3. the day number: rows of teal ink between the band and the chevron, at 1024 and at 32 px (tile = 824 / 1024 of the size)
        func inkRows(_ rep: NSBitmapImageRep, _ size: Int, tolerance: Double) -> Int {
            let q = pixels(rep), k = Double(size) / 1024
            var rows = 0
            for yy in Int(360 * k)..<Int(790 * k) {
                for xx in 0..<size where deltaE({ let c = q.at(xx, yy); return (c.0, c.1, c.2) }(), hex(0x0b6e87)) < tolerance { rows += 1; break }
            }
            return rows
        }
        let h1024 = inkRows(big, 1024, tolerance: 12), h32 = inkRows(render(date: date, size: 32), 32, tolerance: 30)
        line(Double(h1024) >= 0.45 * 824, String(format: "day number height at 1024: %d of 824 = %.0f%% of the tile (at least 45%%)", h1024, Double(h1024) / 824 * 100))
        line(Double(h32) >= 0.45 * 824 * 32 / 1024, String(format: "day number height at 32: %d of %.1f = %.0f%% of the tile (at least 45%%)", h32, 824.0 * 32 / 1024, Double(h32) / (824.0 * 32 / 1024) * 100))

        // 4. the pictures themselves, for a fixed date
        print("png 1024 \(parts(for: date).weekday) \(parts(for: date).day): \(sha(png(of: big, size: 1024)))")
        print("png 32 \(parts(for: date).weekday) \(parts(for: date).day): \(sha(png(of: big, size: 32)))")
        print("png 1024 draw size 1024: \(sha(big.representation(using: .png, properties: [:])))")
        print(ok ? "date icon check: all good" : "date icon check: FAILED")
    }
}
