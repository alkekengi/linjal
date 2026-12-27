// Draws the 1280x640 picture that GitHub and chats show next to a link to Linjal:
// swift web/social.swift <title font.ttf> <text font.ttf> <picture.png>
import AppKit

let size = NSSize(width: 1280, height: 640), ruler: CGFloat = 36
let ink = NSColor(srgbRed: 0.114, green: 0.114, blue: 0.122, alpha: 1), blue = NSColor(srgbRed: 0.141, green: 0.345, blue: 1, alpha: 1)
let yellow = NSColor(srgbRed: 1, green: 0.82, blue: 0.231, alpha: 1)
func font(_ file: Int, _ size: CGFloat, _ weight: Int) -> NSFont {
    let url = URL(fileURLWithPath: CommandLine.arguments[file]) as CFURL
    CTFontManagerRegisterFontsForURL(url, .process, nil)
    let family = (CTFontManagerCreateFontDescriptorsFromURL(url) as! [NSFontDescriptor])[0]
    return NSFont(descriptor: family.addingAttributes([.variation: [0x77676874: weight]]), size: size)!
}
func fill(_ color: NSColor, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) { color.setFill(); NSRect(x: x, y: y, width: w, height: h).fill() }

let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1280, pixelsHigh: 640, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                             colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!.retagging(with: .sRGB)!
let context = NSGraphicsContext(bitmapImageRep: image)!, cg = context.cgContext
NSGraphicsContext.current = context
/// Text on its baseline; y counts from the top. Returns the box of the letters themselves, also from the top.
@discardableResult func write(_ text: String, _ x: CGFloat, _ y: CGFloat, _ font: NSFont, _ color: NSColor, _ spacing: CGFloat = 0) -> NSRect {
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .kern: spacing]))
    cg.textPosition = CGPoint(x: x, y: size.height - y); CTLineDraw(line, cg)
    let b = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
    return NSRect(x: x + b.minX, y: y - b.maxY, width: b.width, height: b.height)
}
/// Rectangles counted from the top as well.
func block(_ color: NSColor, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) { fill(color, x, size.height - y - h, w, h) }

block(yellow, 0, 0, size.width, size.height)
let word = write("Linjal", 96, 372, font(1, 376, 600), ink, -14)
let l = word.minX.rounded(.down) - 2, r = word.maxX.rounded(.up) + 2, t = word.minY.rounded(.down) - 2, b = word.maxY.rounded(.up) + 2

// The four guides, the box they close and its two sizes.
for x in [l, r] { block(blue.withAlphaComponent(0.45), x - 1, 0, 2, size.height) }
for y in [t, b] { block(blue.withAlphaComponent(0.45), 0, y - 1, size.width, 2) }
for (x, y, w, h) in [(l - 2, t - 2, r - l + 4, 4), (l - 2, b - 2, r - l + 4, 4), (l - 2, t - 2, 4, b - t + 4), (r - 2, t - 2, 4, b - t + 4)] { block(blue, x, y, w, h) }
let label = font(2, 24, 600)
func chip(_ value: CGFloat, _ place: (CGFloat) -> NSPoint) {
    let text = String(Int(value)), w = ceil(text.size(withAttributes: [.font: label]).width) + 24, at = place(w)
    block(blue, at.x, at.y, w, 38); write(text, at.x + 12, at.y + 27, label, .white)
}
chip(r - l) { NSPoint(x: ((l + r - $0) / 2).rounded(), y: t - 50) }
chip(b - t) { _ in NSPoint(x: r + 14, y: ((t + b) / 2 - 19).rounded()) }

write("Rulers and guides for your whole screen.", l + 2, 530, font(2, 46, 600), ink)
write("On top of any Mac app, on every display. Free and open source.", l + 2, 584, font(2, 30, 400), ink)

// Rulers.
block(.white, 0, 0, size.width, ruler); block(.white, 0, 0, ruler, size.height)
let small = font(2, 15, 500)
for n in stride(from: 0, to: 1280, by: 10) {
    let at = ruler + CGFloat(n), long = n % 100 == 0, mark: CGFloat = long ? ruler : n % 50 == 0 ? 13 : 8
    block(ink, at, ruler - mark, long ? 2 : 1, mark); block(ink, ruler - mark, at, mark, long ? 2 : 1)
    guard long else { continue }
    if n < 1200 { write(String(n), at + 7, 17, small, ink) }
    cg.saveGState(); cg.translateBy(x: 6, y: size.height - at - 7); cg.rotate(by: -.pi / 2)
    cg.translateBy(x: 0, y: -size.height); write(String(n), 0, 0, small, ink); cg.restoreGState()
}
block(ink, 0, ruler - 2, size.width, 2); block(ink, ruler - 2, 0, 2, size.height); block(ink, 0, 0, ruler, ruler)
write("px", 9, 23, font(2, 16, 600), .white)
try! image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[3]))
