// Draws the installer's window at 1x and 2x: swift Installer/background.swift <font.ttf> <folder>
import AppKit

let size = NSSize(width: 640, height: 432), ruler: CGFloat = 22, middle: CGFloat = 196
let app: CGFloat = 176, applications: CGFloat = 480, half: CGFloat = 60
let ink = NSColor(srgbRed: 0.114, green: 0.114, blue: 0.122, alpha: 1), blue = NSColor(srgbRed: 0.141, green: 0.345, blue: 1, alpha: 1)
let yellow = NSColor(srgbRed: 1, green: 0.82, blue: 0.231, alpha: 1)
CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL, .process, nil)
let family = (CTFontManagerCreateFontDescriptorsFromURL(URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL) as! [NSFontDescriptor])[0]
func font(_ size: CGFloat, _ weight: Int) -> NSFont {
    NSFont(descriptor: family.addingAttributes([.variation: [0x77676874: weight]]), size: size)!
}
func fill(_ color: NSColor, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) { color.setFill(); NSRect(x: x, y: y, width: w, height: h).fill() }
func write(_ text: String, _ x: CGFloat, _ y: CGFloat, _ font: NSFont, _ color: NSColor) { text.draw(at: NSPoint(x: x, y: y), withAttributes: [.font: font, .foregroundColor: color]) }
func chip(_ text: String, centerX: CGFloat, centerY: CGFloat) {
    let f = font(12, 600), w = ceil(text.size(withAttributes: [.font: f]).width) + 12
    fill(blue, round(centerX - w / 2), centerY - 10, w, 20); write(text, round(centerX - w / 2) + 6, centerY - 8, f, .white)
}

for scale in [1, 2] {
    let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale, bitsPerSample: 8,
                                 samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!.retagging(with: .sRGB)!
    image.size = size
    let context = NSGraphicsContext(bitmapImageRep: image)!
    // From the top, like the positions of the icons.
    context.cgContext.translateBy(x: 0, y: size.height); context.cgContext.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context.cgContext, flipped: true)
    fill(yellow, 0, 0, size.width, size.height)

    // The four guides around the app, and the box they close.
    let guide = blue.withAlphaComponent(0.4)
    for x in [app - half, app + half] { fill(guide, x, 0, 1, size.height) }
    for y in [middle - half, middle + half] { fill(guide, 0, y, size.width, 1) }
    blue.setStroke(); let box = NSBezierPath(rect: NSRect(x: app - half, y: middle - half, width: 2 * half, height: 2 * half)); box.lineWidth = 2; box.stroke()
    chip("120", centerX: app, centerY: middle - half - 16)

    // The way to Applications.
    let from = app + half + 28, to = applications - 84
    fill(ink, from, middle - 3, to - from - 4, 6)
    let head = NSBezierPath(); head.move(to: NSPoint(x: to - 19, y: middle - 17)); head.line(to: NSPoint(x: to - 3, y: middle)); head.line(to: NSPoint(x: to - 19, y: middle + 17))
    head.lineWidth = 6; ink.setStroke(); head.stroke()

    // Rulers.
    fill(.white, 0, 0, size.width, ruler); fill(.white, 0, 0, ruler, size.height)
    let small = font(9, 500)
    for n in stride(from: 0, to: Int(size.width), by: 10) {
        let at = ruler + CGFloat(n), long = n % 100 == 0
        fill(ink, at, long ? 0 : ruler - 5, 1, long ? ruler : 5); fill(ink, long ? 0 : ruler - 5, at, long ? ruler : 5, 1)
        guard long, n < 600 else { continue }
        write(String(n), at + 4, 2, small, ink)
        let turn = NSAffineTransform(); NSGraphicsContext.saveGraphicsState()
        turn.translateX(by: 13, yBy: at + 4); turn.rotate(byDegrees: 90); turn.concat(); write(String(n), 0, 0, small, ink); NSGraphicsContext.restoreGraphicsState()
    }
    fill(ink, 0, ruler - 1, size.width, 1); fill(ink, ruler - 1, 0, 1, size.height); fill(ink, 0, 0, ruler, ruler)
    write("px", 5, 4, font(10, 600), .white)
    try! image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[2] + (scale == 1 ? "/background.png" : "/background@2x.png")))
}
