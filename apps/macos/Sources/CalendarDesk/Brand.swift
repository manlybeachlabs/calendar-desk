import Cocoa

// MARK: - The Calendar Desk brand: the logo (light and dark) and the accent colour
// The artwork is the owner's set in shared/brand/calendar-desk/ (copies: apps/macos/assets/AppIcon.icns = light logo, apps/macos/assets/AppIcon-dark.icns = dark logo).

// (the enum itself, with the links of Manly Beach Labs, is in Links+Brand.swift)
extension Brand {
    /// The accent of Calendar Desk's own windows: purple #6450D5 in light appearance, #7961E3 in dark.
    static let accent = NSColor(name: "CalendarDeskAccent") { appearance in
        isDark(appearance)
            ? NSColor(srgbRed: 0x79 / 255.0, green: 0x61 / 255.0, blue: 0xE3 / 255.0, alpha: 1)
            : NSColor(srgbRed: 0x64 / 255.0, green: 0x50 / 255.0, blue: 0xD5 / 255.0, alpha: 1)
    }

    /// The accent as text (a link) on a window background: in dark appearance a lighter purple, #A898F0 (6.7:1), because #7961E3 is
    /// 3.7:1 there. Fills (buttons) keep `accent`.
    static let accentText = NSColor(name: "CalendarDeskAccentText") { appearance in
        isDark(appearance)
            ? NSColor(srgbRed: 0xA8 / 255.0, green: 0x98 / 255.0, blue: 0xF0 / 255.0, alpha: 1)
            : NSColor(srgbRed: 0x64 / 255.0, green: 0x50 / 255.0, blue: 0xD5 / 255.0, alpha: 1)
    }

    static func isDark(_ appearance: NSAppearance) -> Bool {
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }

    /// The logo file (`AppIcon` or `AppIcon-dark`): from the app bundle, else (a development build) from assets/ above the executable.
    static func logo(dark: Bool) -> NSImage? {
        let name = dark ? "AppIcon-dark" : "AppIcon"
        if Bundle.main.bundleIdentifier != nil, let p = Bundle.main.path(forResource: name, ofType: "icns"), let i = NSImage(contentsOfFile: p) { return i }
        var dir = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL.deletingLastPathComponent()
        for _ in 0..<5 {
            if let i = NSImage(contentsOf: dir.appendingPathComponent("assets/\(name).icns")) { return i }
            dir.deleteLastPathComponent()
        }
        return nil
    }

    /// One small bitmap of the logo (twice the point size, for sharp edges on Retina): the .icns holds sizes up to 1024 px and a
    /// window that stays open should not keep those in memory.
    static func bitmap(dark: Bool, points: CGFloat) -> NSBitmapImageRep? {
        guard let src = logo(dark: dark) else { return nil }
        let px = Int(points * 2)
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                         isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = NSSize(width: points, height: points)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        src.draw(in: NSRect(x: 0, y: 0, width: points, height: points), from: .zero, operation: .copy, fraction: 1)
        return rep
    }

    /// The logo as PNG data (for the Calendar window's tab and header).
    static func png(dark: Bool, points: CGFloat) -> Data? { bitmap(dark: dark, points: points)?.representation(using: .png, properties: [:]) }
}

/// The icon our windows show: the light logo in light appearance, the dark logo in dark appearance. The choice is made when the
/// image is drawn (it looks at the appearance it is drawn in), so a window follows the Mac's appearance without being rebuilt.
func appIconImage(points: CGFloat = 96) -> NSImage {
    guard let light = Brand.bitmap(dark: false, points: points) else { return NSApp.applicationIconImage }
    let dark = Brand.bitmap(dark: true, points: points) ?? light
    return NSImage(size: NSSize(width: points, height: points), flipped: false) { rect in
        let rep = Brand.isDark(NSAppearance.currentDrawing()) ? dark : light
        rep.draw(in: rect)
        return true
    }
}
