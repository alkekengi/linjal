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
    var markerFont: NSFont = .monospacedDigitSystemFont(ofSize: 9, weight: .semibold)
    var markerBackground: NSColor = NSColor.windowBackgroundColor.withAlphaComponent(0.95)
    var majorTickLength: CGFloat = 6
    var minorTickLength: CGFloat = 3
    var tickLineWidth: CGFloat = 1
    var handleFill: NSColor = NSColor.windowBackgroundColor.blended(withFraction: 0.3, of: .labelColor) ?? .controlBackgroundColor
    var handleStroke: NSColor = .labelColor
    var markerColors: [NSColor] = [.systemRed, .systemOrange, .systemYellow, .systemGreen, .systemBlue, .systemPurple]
    var accentColor: NSColor = .controlAccentColor
    var useRoundedBands = false

    static func style(for theme: RulerTheme) -> RulerThemeStyle {
        var style = RulerThemeStyle()
        switch theme {
        case .apple:
            break
        case .cyberpunk:
            let cyan = color(0.0, 0.95, 1.0)
            let magenta = color(1.0, 0.15, 0.75)
            style.bandBackground = color(0.04, 0.03, 0.10)
            style.bandAlpha = 1
            style.badgeBackground = color(0.17, 0.04, 0.22)
            style.labelColor = cyan
            style.tickColor = cyan
            style.minorTickColor = magenta
            style.separatorColor = magenta
            style.font = .monospacedSystemFont(ofSize: 10, weight: .bold)
            style.badgeFont = .monospacedSystemFont(ofSize: 9, weight: .bold)
            style.markerFont = .monospacedSystemFont(ofSize: 10, weight: .bold)
            style.markerBackground = style.bandBackground
            style.tickLineWidth = 2.5
            style.handleFill = style.badgeBackground
            style.handleStroke = cyan
            style.markerColors = [magenta, cyan, color(1, 0.8, 0.1), color(0.55, 0.3, 1), color(0.2, 1, 0.5), color(1, 0.4, 0.4)]
        case .brutalism:
            let red = color(1, 0, 0)
            style.bandBackground = color(1, 1, 0.96)
            style.bandAlpha = 1
            style.badgeBackground = red
            style.labelColor = .white
            style.tickColor = .black
            style.minorTickColor = .black
            style.separatorColor = .black
            style.font = .systemFont(ofSize: 10, weight: .bold)
            style.badgeFont = .systemFont(ofSize: 9, weight: .heavy)
            style.markerFont = .systemFont(ofSize: 10, weight: .bold)
            style.markerBackground = style.bandBackground
            style.tickLineWidth = 4
            style.handleFill = red
            style.handleStroke = .black
            style.markerColors = [red, .black, red, .black, red, .black]
        case .minimal:
            let gray = color(0.45, 0.47, 0.49)
            style.bandBackground = color(0.95, 0.95, 0.96)
            style.bandAlpha = 0.82
            style.badgeBackground = color(0.92, 0.92, 0.93).withAlphaComponent(0.82)
            style.labelColor = gray
            style.tickColor = gray
            style.minorTickColor = gray.withAlphaComponent(0.65)
            style.separatorColor = gray.withAlphaComponent(0.25)
            style.font = .systemFont(ofSize: 9, weight: .regular)
            style.badgeFont = .systemFont(ofSize: 8, weight: .regular)
            style.markerFont = .systemFont(ofSize: 9, weight: .medium)
            style.markerBackground = style.bandBackground.withAlphaComponent(0.95)
            style.majorTickLength = 6
            style.minorTickLength = 3
            style.tickLineWidth = 0.7
            style.handleFill = color(0.85, 0.85, 0.86)
            style.handleStroke = gray
            style.markerColors = [gray, color(0.38, 0.54, 0.62), color(0.55, 0.48, 0.56), color(0.48, 0.58, 0.50), color(0.61, 0.52, 0.45), color(0.50, 0.51, 0.62)]
        case .windows:
            let blue = color(0, 120.0 / 255, 212.0 / 255)
            let dark = color(0.18, 0.18, 0.18)
            style.bandBackground = color(243.0 / 255, 243.0 / 255, 243.0 / 255)
            style.bandAlpha = 1
            style.badgeBackground = color(0.85, 0.88, 0.91)
            style.labelColor = dark
            style.tickColor = dark
            style.minorTickColor = dark
            style.separatorColor = color(0.60, 0.60, 0.60)
            style.font = NSFont(name: "Segoe UI", size: 10) ?? .systemFont(ofSize: 10)
            style.badgeFont = NSFont(name: "Segoe UI", size: 9) ?? .systemFont(ofSize: 9, weight: .semibold)
            style.markerFont = NSFont(name: "Segoe UI", size: 10) ?? .systemFont(ofSize: 10, weight: .semibold)
            style.markerBackground = style.bandBackground
            style.handleFill = blue
            style.handleStroke = .white
            style.markerColors = [blue, color(0.75, 0.18, 0.18), color(0.06, 0.50, 0.32), color(0.53, 0.25, 0.66), color(0.80, 0.40, 0.05), dark]
        case .cartoon:
            let brown = color(0.31, 0.19, 0.13)
            style.bandBackground = color(1, 0.95, 0.78)
            style.bandAlpha = 1
            style.badgeBackground = color(1, 0.78, 0.36)
            style.labelColor = brown
            style.tickColor = color(0.91, 0.29, 0.32)
            style.minorTickColor = color(0.12, 0.56, 0.63)
            style.separatorColor = brown
            style.font = NSFont(name: "Arial Rounded MT Bold", size: 10) ?? .systemFont(ofSize: 10, weight: .bold)
            style.badgeFont = NSFont(name: "Arial Rounded MT Bold", size: 9) ?? .systemFont(ofSize: 9, weight: .bold)
            style.markerFont = NSFont(name: "Arial Rounded MT Bold", size: 10) ?? .systemFont(ofSize: 10, weight: .bold)
            style.markerBackground = style.bandBackground
            style.tickLineWidth = 3
            style.handleFill = color(1, 0.78, 0.36)
            style.handleStroke = brown
            style.markerColors = [color(0.85, 0.18, 0.25), color(0.06, 0.48, 0.55), color(0.59, 0.29, 0.65), color(0.29, 0.55, 0.18), color(0.85, 0.39, 0.08), brown]
            style.useRoundedBands = true
        case .architect:
            let cyan = color(0.45, 0.92, 1)
            style.bandBackground = color(0.04, 0.20, 0.38)
            style.bandAlpha = 1
            style.badgeBackground = color(0.05, 0.29, 0.50)
            style.labelColor = color(0.90, 0.97, 1)
            style.tickColor = style.labelColor
            style.minorTickColor = cyan
            style.separatorColor = cyan.withAlphaComponent(0.6)
            style.font = .monospacedSystemFont(ofSize: 10, weight: .regular)
            style.badgeFont = .monospacedSystemFont(ofSize: 9, weight: .semibold)
            style.markerFont = .monospacedSystemFont(ofSize: 10, weight: .semibold)
            style.markerBackground = style.bandBackground
            style.handleFill = style.badgeBackground
            style.handleStroke = cyan
            style.markerColors = [cyan, color(0.75, 1, 1), color(0.2, 0.75, 0.94), color(0.50, 0.82, 1), color(0.25, 1, 0.85), color(0.85, 0.95, 1)]
        case .invisible:
            style.bandBackground = .clear
            style.bandAlpha = 0
            style.badgeBackground = .clear
            style.separatorColor = .clear
            style.labelColor = .labelColor
            style.tickColor = .labelColor
            style.minorTickColor = .labelColor
            style.tickLineWidth = 0.7
            style.handleFill = .clear
        }
        style.accentColor = theme == .invisible ? .controlAccentColor : style.tickColor
        return style
    }

    private static func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)
    }
}
