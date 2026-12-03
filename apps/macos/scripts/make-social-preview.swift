// Draws social-preview.png (1280 x 640) for the GitHub repository's social image, the same way every time.
//   swift scripts/make-social-preview.swift <logo.png> <output.png>
// <logo.png> is the brand light logo (shared/brand/calendar-desk/png/calendar-desk-light-logo/1024.png).
import AppKit

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}
guard CommandLine.arguments.count == 3, let logo = NSImage(contentsOfFile: CommandLine.arguments[1]) else { print("usage: make-social-preview.swift <logo.png> <output.png>"); exit(2) }
let w = 1280, h = 640
guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
      let ctx = NSGraphicsContext(bitmapImageRep: rep) else { fatalError("no bitmap") }
rep.size = NSSize(width: w, height: h)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = ctx
// AppKit's y runs up here: the gradient goes from the brand's light purple (top) to its dark purple (bottom)
NSGradient(colors: [color(0x6450D5), color(0x34218F)])!.draw(in: NSRect(x: 0, y: 0, width: w, height: h), angle: -90)

let left: CGFloat = 90
func text(_ s: String, size: CGFloat, weight: NSFont.Weight, alpha: CGFloat, y: CGFloat, width: CGFloat = 640) {
    let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: NSColor.white.withAlphaComponent(alpha)]
    NSAttributedString(string: s, attributes: attrs).draw(in: NSRect(x: left, y: y, width: width, height: size * 1.4))
}
text("Calendar Desk", size: 84, weight: .bold, alpha: 1, y: 330)
text("Google Calendar on your desk.", size: 38, weight: .regular, alpha: 0.95, y: 262, width: 700)
text("Manly Beach Labs", size: 26, weight: .medium, alpha: 0.8, y: 70)

logo.draw(in: NSRect(x: 1280 - 90 - 380, y: 130, width: 380, height: 380), from: .zero, operation: .sourceOver, fraction: 1)
NSGraphicsContext.restoreGraphicsState()
guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("no png") }
do { try png.write(to: URL(fileURLWithPath: CommandLine.arguments[2])) } catch { fatalError("cannot write: \(error)") }
