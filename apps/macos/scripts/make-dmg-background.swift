// Draws the background of the Calendar Desk disk image window, the same way every time (no clock, no randomness).
//   swiftc / swift scripts/make-dmg-background.swift <output-folder>
// Writes <output-folder>/background.png (540 x 360 points) and background-2x.png (1080 x 720 pixels).
// The window is 540 x 360 points; the app icon sits at (140,170) and Applications at (400,170) (see build-release.sh),
// so the arrow runs between them and the words sit above. Brand purple: #6450D5 to #34218F (shared/brand/calendar-desk/README.md).
import AppKit

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func draw(scale: Int, to path: String) {
    let w = 540, h = 360
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w * scale, pixelsHigh: h * scale, bitsPerSample: 8, samplesPerPixel: 4,
                                     hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
          let ctx = NSGraphicsContext(bitmapImageRep: rep) else { fatalError("no bitmap") }
    rep.size = NSSize(width: w, height: h)                       // drawing is in points; the file is 72 dpi at 1x, 144 dpi at 2x
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    ctx.cgContext.scaleBy(x: CGFloat(scale), y: CGFloat(scale))   // a bitmap context counts in pixels: scale it, so 1 unit is 1 point at 1x and at 2x
    func Y(_ fromTop: CGFloat) -> CGFloat { CGFloat(h) - fromTop }   // Finder counts from the top, AppKit from the bottom

    // paper: a very light purple-grey, lighter toward the middle
    NSGradient(colors: [color(0xFFFFFF), color(0xEDEDF5)])!.draw(in: NSRect(x: 0, y: 0, width: w, height: h), angle: -90)

    // the words
    let para = NSMutableParagraphStyle(); para.alignment = .center
    let title: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 20, weight: .semibold), .foregroundColor: color(0x34218F), .paragraphStyle: para]
    NSAttributedString(string: "Drag Calendar Desk to Applications", attributes: title).draw(in: NSRect(x: 0, y: Y(82), width: CGFloat(w), height: 30))

    // the next step, small and quiet, under the two icons
    let sub: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13, weight: .regular), .foregroundColor: color(0x6B6A80), .paragraphStyle: para]
    NSAttributedString(string: "Then open Calendar Desk from your Applications folder.", attributes: sub).draw(in: NSRect(x: 0, y: Y(318), width: CGFloat(w), height: 20))

    // the arrow, centred between the two icons at y = 170: a shaft and a head, in the brand gradient
    let shaft = NSBezierPath(); shaft.lineWidth = 8; shaft.lineCapStyle = .round
    shaft.move(to: NSPoint(x: 214, y: Y(170))); shaft.line(to: NSPoint(x: 312, y: Y(170)))
    let head = NSBezierPath(); head.lineWidth = 8; head.lineCapStyle = .round; head.lineJoinStyle = .round
    head.move(to: NSPoint(x: 298, y: Y(150))); head.line(to: NSPoint(x: 326, y: Y(170))); head.line(to: NSPoint(x: 298, y: Y(190)))
    color(0x6450D5).setStroke(); shaft.stroke(); head.stroke()

    NSGraphicsContext.restoreGraphicsState()
    guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("no png") }
    do { try png.write(to: URL(fileURLWithPath: path)) } catch { fatalError("cannot write \(path): \(error)") }
}

guard CommandLine.arguments.count == 2 else { print("usage: make-dmg-background.swift <output-folder>"); exit(2) }
let out = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
draw(scale: 1, to: out + "/background.png")
draw(scale: 2, to: out + "/background-2x.png")
