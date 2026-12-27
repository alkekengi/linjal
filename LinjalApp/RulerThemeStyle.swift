import AppKit
import LinjalCore

struct RulerThemeStyle {
    var bandBackground: NSColor = .windowBackgroundColor
    var bandAlpha: CGFloat = 0.90
    var badgeBackground: NSColor = (NSColor.windowBackgroundColor.blended(withFraction: 0.15, of: .labelColor) ?? .windowBackgroundColor).withAlphaComponent(0.90)
    var labelColor: NSColor = .labelColor
    var tickColor: NSColor = .labelColor
    var minorTickColor: NSColor = .labelColor
    var separatorColor: NSColor = .separatorColor
    var font: NSFont = .monospacedDigitSystemFont(ofSize: 10, weight: .regular)
    var badgeFont: NSFont = .monospacedDigitSystemFont(ofSize: 9, weight: .semibold)
    var guideFont: NSFont = .monospacedDigitSystemFont(ofSize: 9, weight: .semibold)
    var guideBackground: NSColor = NSColor.windowBackgroundColor.withAlphaComponent(0.95)
    var majorTickLength: CGFloat = 6
    var minorTickLength: CGFloat = 3
    var tickLineWidth: CGFloat = 1
    var handleFill: NSColor = NSColor.windowBackgroundColor.blended(withFraction: 0.3, of: .labelColor) ?? .controlBackgroundColor
    var handleStroke: NSColor = .labelColor
    static let guideColorNames = [L("Red"), L("Orange"), L("Yellow"), L("Green"), L("Blue"), L("Purple")]
    var guideColors: [NSColor] = [.systemRed, .systemOrange, .systemYellow, .systemGreen, .systemBlue, .systemPurple]

    /// Drawn once: menus ask for their images again and again while the pointer moves.
    @MainActor private static let swatches: [NSImage] = RulerThemeStyle().guideColors.map { color in
        let size = NSSize(width: 12, height: 12)
        let image = NSImage(size: size)
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 24, pixelsHigh: 24, bitsPerSample: 8,
                                            samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return image }
        bitmap.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        color.setFill()
        NSBezierPath(ovalIn: NSRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)).fill()
        NSGraphicsContext.restoreGraphicsState()
        image.addRepresentation(bitmap)
        return image
    }

    @MainActor static func swatch(_ index: Int) -> NSImage { swatches[index] }

    static func style(for theme: RulerTheme) -> RulerThemeStyle {
        var style = RulerThemeStyle()
        if theme == .invisible {
            style.bandBackground = .clear
            style.bandAlpha = 0
            style.badgeBackground = .clear
            style.separatorColor = .clear
            style.tickLineWidth = 0.7
            style.handleFill = .clear
        }
        return style
    }
}
