import Cocoa
import CryptoKit

// MARK: - The date icon of the Calendar app
// Draws today's date as the icon of the Calendar app: the owner's "date" icon of the Calendar Desk brand set
// (assets/brand/calendar-desk, generate.py with kind='date'), redrawn 1:1 in AppKit and CoreGraphics: the rounded tile, the paper with its
// folded lower-right corner, the purple header band with two binder rings and the lightning mark, the weekday ("Wed"), the day
// ("02") and the month ("DEC"). Light and dark art differ only in colour. No qlmanage, no Python, no developer tools.
// Calendar Desk refreshes it at midnight, when the Mac wakes up and when the Mac switches between light and dark.
// CalendarDesk --date-icon-check prints the measurements the tests pin (band hue, colour distances, readability, PNG hashes).

enum DateIcon {
    /// "Wed", "02", "DEC" for a date (English, so the icon does not depend on the Mac's language).
    static func parts(for date: Date) -> (weekday: String, day: String, month: String) {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE"; let wd = f.string(from: date)
        f.dateFormat = "dd"; let d = f.string(from: date)
        f.dateFormat = "MMM"; let m = f.string(from: date).uppercased()
        return (wd, d, m)
    }

    /// True when the Mac is in dark appearance (the system setting; absent in light).
    static var systemIsDark: Bool { UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark" }

    /// The colours of generate.py, one set per appearance.
    struct Palette {
        let tile: (NSColor, NSColor), border: NSColor, purple: (NSColor, NSColor), paper: (NSColor, NSColor), fold: (NSColor, NSColor)
        let ring: (NSColor, NSColor), ink: NSColor, secondary: NSColor, tileShadow: NSColor, bodyShadow: NSColor
        let purpleDark: NSColor, bolt: NSColor
        static func hex(_ v: UInt32, _ a: CGFloat = 1) -> NSColor {
            NSColor(srgbRed: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: a)
        }
        static let light = Palette(tile: (hex(0xFFFFFF), hex(0xEDEDF5)), border: hex(0xEEEEF6), purple: (hex(0x6450D5), hex(0x34218F)),
                                   paper: (hex(0xFFFFFF), hex(0xF8F8FC)), fold: (hex(0xE5E3F4), hex(0xC9C6E7)), ring: (hex(0xFFFFFF), hex(0xD5D3EB)),
                                   ink: hex(0x18243A), secondary: hex(0x788092), tileShadow: hex(0x4B3C91, 0.13), bodyShadow: hex(0x271956, 0.15),
                                   purpleDark: hex(0x34218F), bolt: hex(0x36238F))
        static let dark = Palette(tile: (hex(0x282736), hex(0x15151F)), border: hex(0x393847), purple: (hex(0x7961E3), hex(0x4D36B6)),
                                  paper: (hex(0x302E42), hex(0x222131)), fold: (hex(0x7162A4), hex(0x3B355D)), ring: (hex(0xE8E4F9), hex(0xA9A0D0)),
                                  ink: hex(0xF7F7FC), secondary: hex(0xAAA6C2), tileShadow: hex(0x000000, 0.20), bodyShadow: hex(0x271956, 0.15),
                                  purpleDark: hex(0x4D36B6), bolt: hex(0xE9E5FF))
    }

    /// The lightning mark of generate.py (centred on 0, 0), moved to `x`, `y` and scaled.
    private static func lightning(x: CGFloat, y: CGFloat, scale k: CGFloat) -> CGPath {
        let p = CGMutablePath()
        func pt(_ a: CGFloat, _ b: CGFloat) -> CGPoint { CGPoint(x: x + a * k, y: y + b * k) }
        p.move(to: pt(-8, -106)); p.addLine(to: pt(39, -106)); p.addQuadCurve(to: pt(44, -96), control: pt(49, -106))
        p.addLine(to: pt(8, -26)); p.addLine(to: pt(53, -26)); p.addQuadCurve(to: pt(58, -15), control: pt(66, -26))
        p.addLine(to: pt(-40, 106)); p.addQuadCurve(to: pt(-44, 102), control: pt(-48, 116))
        p.addLine(to: pt(-16, 18)); p.addLine(to: pt(-58, 18)); p.addQuadCurve(to: pt(-62, 9), control: pt(-68, 18))
        p.addLine(to: pt(-18, -100)); p.addQuadCurve(to: pt(-8, -106), control: pt(-15, -106)); p.closeSubpath()
        return p
    }

    /// The 1024 x 1024 artwork (the tile is 848 x 848 at 88, 88), drawn in the coordinates of the SVG (y down).
    static func render(date: Date, size: Int = 1024, dark: Bool = false) -> NSBitmapImageRep {
        let (wd, day, month) = parts(for: date)
        let pal = dark ? Palette.dark : Palette.light
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = NSSize(width: size, height: size)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        guard let base = NSGraphicsContext(bitmapImageRep: rep) else { return rep }
        let cg = base.cgContext
        let s = CGFloat(size) / 1024
        cg.translateBy(x: 0, y: CGFloat(size)); cg.scaleBy(x: s, y: -s)       // SVG coordinates: 0, 0 at the top left, 1024 units wide
        NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)

        func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
            CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
        }
        func gradient(_ path: CGPath, _ c: (NSColor, NSColor)) {   // top to bottom over the shape's own bounds, like objectBoundingBox
            let b = path.boundingBoxOfPath
            guard let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [c.0.cgColor, c.1.cgColor] as CFArray, locations: nil) else { return }
            cg.saveGState(); cg.addPath(path); cg.clip()
            cg.drawLinearGradient(g, start: CGPoint(x: b.midX, y: b.minY), end: CGPoint(x: b.midX, y: b.maxY), options: [])
            cg.restoreGState()
        }
        // A blurred shadow of a shape (the SVG filter's Gaussian blur of `std`): NSShadow's blur radius is twice the deviation. The
        // offset and blur are in device units, so they scale with the picture; the offset points down in the image (negative y).
        func shadowed(_ path: CGPath, color: NSColor, std: CGFloat, dy: CGFloat) {
            NSGraphicsContext.saveGraphicsState()
            let sh = NSShadow()
            sh.shadowColor = color; sh.shadowOffset = NSSize(width: 4096 * s, height: -dy * s); sh.shadowBlurRadius = 2 * std * s
            sh.set()
            // the shape is drawn far to the left, outside the picture, and its shadow is moved back: only the blur shows
            cg.translateBy(x: -4096, y: 0); cg.addPath(path); cg.setFillColor(NSColor.black.cgColor); cg.fillPath()
            NSGraphicsContext.restoreGraphicsState()
        }
        // the tile
        let tile = rounded(88, 88, 848, 848, 212)
        shadowed(rounded(88, 96, 848, 848, 212), color: pal.tileShadow, std: 17, dy: 12)
        gradient(tile, pal.tile)
        cg.saveGState(); cg.addPath(tile); cg.setStrokeColor(pal.border.cgColor); cg.setLineWidth(2); cg.strokePath(); cg.restoreGState()

        // the paper, the band and the folded corner
        shadowed(rounded(169, 216, 686, 655, 106), color: pal.bodyShadow, std: 10, dy: 10)
        let paper = CGMutablePath()
        paper.move(to: CGPoint(x: 275, y: 214)); paper.addLine(to: CGPoint(x: 749, y: 214)); paper.addQuadCurve(to: CGPoint(x: 855, y: 320), control: CGPoint(x: 855, y: 214))
        paper.addLine(to: CGPoint(x: 855, y: 738)); paper.addQuadCurve(to: CGPoint(x: 729, y: 866), control: CGPoint(x: 855, y: 866))
        paper.addLine(to: CGPoint(x: 275, y: 866)); paper.addQuadCurve(to: CGPoint(x: 169, y: 760), control: CGPoint(x: 169, y: 866))
        paper.addLine(to: CGPoint(x: 169, y: 320)); paper.addQuadCurve(to: CGPoint(x: 275, y: 214), control: CGPoint(x: 169, y: 214)); paper.closeSubpath()
        gradient(paper, pal.paper)
        let band = CGMutablePath()
        band.move(to: CGPoint(x: 275, y: 214)); band.addLine(to: CGPoint(x: 749, y: 214)); band.addQuadCurve(to: CGPoint(x: 855, y: 320), control: CGPoint(x: 855, y: 214))
        band.addLine(to: CGPoint(x: 855, y: 454)); band.addLine(to: CGPoint(x: 169, y: 454)); band.addLine(to: CGPoint(x: 169, y: 320))
        band.addQuadCurve(to: CGPoint(x: 275, y: 214), control: CGPoint(x: 169, y: 214)); band.closeSubpath()
        gradient(band, pal.purple)
        let fold = CGMutablePath()
        fold.move(to: CGPoint(x: 727, y: 866)); fold.addQuadCurve(to: CGPoint(x: 744, y: 822), control: CGPoint(x: 744, y: 849))
        fold.addLine(to: CGPoint(x: 744, y: 796)); fold.addQuadCurve(to: CGPoint(x: 784, y: 757), control: CGPoint(x: 744, y: 757))
        fold.addLine(to: CGPoint(x: 809, y: 757)); fold.addQuadCurve(to: CGPoint(x: 855, y: 738), control: CGPoint(x: 837, y: 757))
        fold.addQuadCurve(to: CGPoint(x: 727, y: 866), control: CGPoint(x: 851, y: 855)); fold.closeSubpath()
        gradient(fold, pal.fold)

        // the binder rings
        for x: CGFloat in [309, 659] {
            let back = rounded(x, 159 + 7, 56, 128, 28)
            cg.saveGState(); cg.setAlpha(0.45); cg.addPath(back); cg.setFillColor(pal.purpleDark.cgColor); cg.fillPath(); cg.restoreGState()
            gradient(rounded(x, 159, 56, 120, 28), pal.ring)
        }
        // the lightning mark in the band (white in both appearances)
        cg.addPath(lightning(x: 400, y: 361, scale: 0.48)); cg.setFillColor(NSColor.white.cgColor); cg.fillPath()

        // the text: weekday, day, month. `x` is the middle of the text, `baseline` its baseline (SVG text-anchor="middle")
        func draw(_ text: String, size fs: CGFloat, color: NSColor, kern: CGFloat, x: CGFloat, baseline: CGFloat) {
            let font = NSFont.systemFont(ofSize: fs, weight: .bold)
            let str = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .kern: kern])
            let w = str.size().width - kern     // no trailing space after the last letter
            str.draw(at: NSPoint(x: x - w / 2, y: baseline - font.ascender))   // flipped drawing: the origin is the top of the line
        }
        draw(wd, size: 96, color: .white, kern: 0, x: 548, baseline: 394)
        draw(day, size: 234, color: pal.ink, kern: -9, x: 512, baseline: 690)
        draw(month, size: 82, color: pal.secondary, kern: 0, x: 512, baseline: 795)
        return rep
    }

    static func png(of image: NSBitmapImageRep, size: Int) -> Data? {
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
    static func icns(date: Date, dark: Bool = false) -> Data? {
        let big = render(date: date, dark: dark)
        let entries: [(String, Int)] = [("icp4", 16), ("icp5", 32), ("ic11", 32), ("ic12", 64), ("ic07", 128), ("ic13", 256), ("ic08", 256), ("ic14", 512), ("ic09", 512), ("ic10", 1024)]
        var body = Data()
        func be32(_ v: Int) -> Data { var x = UInt32(v).bigEndian; return Data(bytes: &x, count: 4) }
        for (type, px) in entries {
            guard let p = png(of: big, size: px) else { return nil }
            body.append(Data(type.utf8)); body.append(be32(p.count + 8)); body.append(p)
        }
        return Data("icns".utf8) + be32(body.count + 8) + body
    }

    /// Only the running app's Dock icon, in the appearance the Mac has now (used when the Mac switches between light and dark).
    static func updateDockIcon(date: Date = now()) {
        guard let site = calendarSite(), FileManager.default.fileExists(atPath: site.profile.path),
              let data = icns(date: date, dark: systemIsDark) else { return }
        _ = try? DockIcon.install(profile: site.profile, icns: data)
        writeClosedAppIcon(data, site: site)   // the closed app follows the Mac's appearance too
    }

    /// The icon of the closed Calendar app (Dock when kept there, Launchpad, Spotlight): its `app.icns`, in the Mac's appearance.
    private static func writeClosedAppIcon(_ data: Data, site: (id: String, profile: URL, name: String)) {
        let app = Config.appsDir.appendingPathComponent("\(site.name).app")
        let file = app.appendingPathComponent("Contents/Resources/app.icns")
        guard FileManager.default.fileExists(atPath: file.deletingLastPathComponent().path), (try? Data(contentsOf: file)) != data else { return }
        guard (try? data.write(to: file, options: .atomic)) != nil else { return }
        if let image = NSImage(data: data) { _ = NSWorkspace.shared.setIcon(image, forFile: app.path, options: []) }
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: app.path)
    }

    /// Writes today's icon into the Calendar app and touches the app so Finder and the Dock notice. Returns a short message.
    @discardableResult
    static func updateCalendarAppIcon(date: Date = now()) throws -> String {
        guard let site = calendarSite() else { throw fail("No Calendar app found. Open Calendar Desk, Settings & More, Set Up Calendar Desk.") }
        let app = Config.appsDir.appendingPathComponent("\(site.name).app")
        let resources = app.appendingPathComponent("Contents/Resources")
        guard FileManager.default.fileExists(atPath: resources.path) else { throw fail("\(app.path) not found.") }
        guard let data = icns(date: date, dark: systemIsDark) else { throw fail("Could not draw the icon.") }   // the closed app: the Mac's appearance
        try data.write(to: resources.appendingPathComponent("app.icns"), options: .atomic)
        // Finder and the Dock cache the icon of a closed app by its file; setting it through NSWorkspace makes them show today's date.
        if let image = NSImage(data: data) { _ = NSWorkspace.shared.setIcon(image, forFile: app.path, options: []) }
        // The running app's Dock icon (see DockIcon.swift) follows the Mac's appearance, so it changes without a restart.
        if FileManager.default.fileExists(atPath: site.profile.path) { _ = try? DockIcon.install(profile: site.profile, icns: data) }
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: app.path)
        let (wd, day, _) = parts(for: date)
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
        // The Mac switched between light and dark: the Dock icon follows (the closed app's file too).
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main) { _ in
            DispatchQueue.global(qos: .utility).async { DateIcon.updateDockIcon() }
        }
        DispatchQueue.global(qos: .utility).async { DateIcon.updateDockIcon() }   // the appearance may have changed while Calendar Desk was closed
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
    /// The two stops of the purple gradient of the light or dark logo (read from the owner's SVG in assets/brand/calendar-desk/svg when
    /// it is found, else the built-in colours of that appearance).
    private static func logoPurpleStops(dark: Bool) -> (UInt32, UInt32, String) {
        let fallback: (UInt32, UInt32, String) = dark ? (0x7961E3, 0x4D36B6, "built-in dark colours") : (0x6450D5, 0x34218F, "built-in colours")
        let file = "/assets/brand/calendar-desk/svg/calendar-desk-\(dark ? "dark" : "light")-logo.svg"
        let dirs = [FileManager.default.currentDirectoryPath, URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().path + "/../.."]
        for d in dirs {
            guard let svg = try? String(contentsOfFile: d + file, encoding: .utf8),
                  let r = svg.range(of: "id=\"purple\"") else { continue }
            let rest = String(svg[r.upperBound...].prefix(200))
            let stops = rest.components(separatedBy: "stop-color=\"#").dropFirst().prefix(2).compactMap { UInt32($0.prefix(6), radix: 16) }
            if stops.count == 2 { return (stops[0], stops[1], "assets/brand/calendar-desk/svg/calendar-desk-\(dark ? "dark" : "light")-logo.svg") }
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
        var f = DateComponents(); f.year = 2026; f.month = 12; f.day = 2; f.hour = 12
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let date = cal.date(from: f)!    // a fixed date: Wednesday 02 December (the date of the brand preview)
        var ok = true
        func line(_ pass: Bool, _ text: String) { print((pass ? "ok   " : "FAIL ") + text); if !pass { ok = false } }
        let p = parts(for: date)
        print("date: \(p.weekday) \(p.day) \(p.month)")

        for dark in [false, true] {
            let name = dark ? "dark" : "light"
            let big = render(date: date, dark: dark)
            let px = pixels(big)

            // 1. the band is the purple of the logo (same place on the gradient), within 10 degrees of hue
            let (s0, s1, src) = logoPurpleStops(dark: dark)
            let y = 300, t = Double(y - 214) / 240      // the band runs from y 214 to 454
            let a = hex(s0), b = hex(s1)
            let ref = (a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t, a.2 + (b.2 - a.2) * t)
            let c0 = px.at(250, y)
            let hIcon = hue((c0.0, c0.1, c0.2)), hRef = hue(ref)
            var dh = abs(hIcon - hRef); if dh > 180 { dh = 360 - dh }
            line(dh <= 10, String(format: "%@: band hue %.0f degrees, logo purple (%@) %.0f degrees, difference %.1f (limit 10)", name, hIcon, src, hRef, dh))

            // 2. no pixel (fully opaque) within delta E 5 of Google's blue #1A73E8 or Apple's red #FF3B30
            var seen = Set<UInt32>(); var minBlue = 999.0, minRed = 999.0
            for yy in 0..<1024 { for xx in 0..<1024 {
                let c = px.at(xx, yy); if c.3 < 0.999 { continue }
                let key = UInt32(c.0 * 255 + 0.5) << 16 | UInt32(c.1 * 255 + 0.5) << 8 | UInt32(c.2 * 255 + 0.5)
                if !seen.insert(key).inserted { continue }
                minBlue = min(minBlue, deltaE((c.0, c.1, c.2), hex(0x1a73e8))); minRed = min(minRed, deltaE((c.0, c.1, c.2), hex(0xff3b30)))
            } }
            line(minBlue > 5, String(format: "%@: nearest pixel to Google blue #1A73E8: delta E %.1f (must be above 5)", name, minBlue))
            line(minRed > 5, String(format: "%@: nearest pixel to red #FF3B30: delta E %.1f (must be above 5)", name, minRed))

            // 3. the day number: rows of ink between the band and the month, at 1024 and at 32 px (the tile is 848 / 1024 of the size)
            let inkColor = dark ? Palette.dark.ink : Palette.light.ink
            let ink = (Double(inkColor.redComponent), Double(inkColor.greenComponent), Double(inkColor.blueComponent))
            func inkRows(_ rep: NSBitmapImageRep, _ size: Int, tolerance: Double) -> Int {
                let q = pixels(rep), k = Double(size) / 1024
                var rows = 0
                for yy in Int(470 * k)..<Int(725 * k) {
                    for xx in Int(300 * k)..<Int(724 * k) where deltaE({ let c = q.at(xx, yy); return (c.0, c.1, c.2) }(), ink) < tolerance { rows += 1; break }
                }
                return rows
            }
            // The owner's artwork sets the digits at 234 pt: a fifth of the tile (848) in height. The floors below are that geometry, so a
            // change that makes the digits smaller fails; they are not a claim that the date is legible in a small Dock (owner question).
            let h1024 = inkRows(big, 1024, tolerance: 12), h32 = inkRows(render(date: date, size: 32, dark: dark), 32, tolerance: 30)
            line(Double(h1024) >= 0.19 * 848, String(format: "%@: day number height at 1024: %d of 848 = %.0f%% of the tile (at least 19%%)", name, h1024, Double(h1024) / 848 * 100))
            line(h32 >= 5, String(format: "%@: day number height at 32: %d px of %.1f = %.0f%% of the tile (at least 5 px)", name, h32, 848.0 * 32 / 1024, Double(h32) / (848.0 * 32 / 1024) * 100))
            for size in [64, 128] {   // what the Dock draws at common sizes (information, no limit: the art is the owner's)
                let h = inkRows(render(date: date, size: size, dark: dark), size, tolerance: 30)
                print(String(format: "info %@: day number height at %d: %d px of %.1f = %.0f%% of the tile", name, size, h, 848.0 * Double(size) / 1024, Double(h) / (848.0 * Double(size) / 1024) * 100))
            }

            // 4. the pictures themselves, for a fixed date
            print("png 1024 \(name) \(p.weekday) \(p.day) \(p.month): \(sha(png(of: big, size: 1024)))")
            print("png 32 \(name) \(p.weekday) \(p.day) \(p.month): \(sha(png(of: big, size: 32)))")
        }
        print(ok ? "date icon check: all good" : "date icon check: FAILED")
    }
}
