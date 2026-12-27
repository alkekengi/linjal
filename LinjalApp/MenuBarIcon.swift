import AppKit

/// A thin carpenter's square shaped as an L like the app icon, with a plus in the space it leaves.
/// Drawn as a template so macOS colors it for light and dark menu bars.
enum MenuBarIcon {
    static func make() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            draw(in: context, scale: max(1, context.userSpaceToDeviceSpaceTransform.a.rounded()))
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Linjal"
        return image
    }

    /// Works in whole pixels of the display, so that every edge is sharp on Retina and non-Retina displays alike.
    private static func draw(in context: CGContext, scale: CGFloat) {
        context.saveGState()
        defer { context.restoreGState() }
        context.scaleBy(x: 1 / scale, y: 1 / scale)
        context.setFillColor(.black)
        let line = (1.5 * scale).rounded(.down)
        let thin = scale
        func points(_ value: CGFloat) -> CGFloat { value * scale }

        // The outline of the L: its shape minus the same shape one line smaller.
        let (start, end, inner) = (points(2), points(16), points(8))
        context.addPath(square(start: start, end: end, inner: inner, radius: points(1)))
        context.addPath(square(start: start + line, end: end - line, inner: inner - line, radius: 0))
        context.fillPath(using: .evenOdd)

        for position in [points(10), points(13)] {
            context.fill(CGRect(x: position, y: start + line, width: thin, height: points(1.5).rounded(.up)))
            context.fill(CGRect(x: start + line, y: position, width: points(1.5).rounded(.up), height: thin))
        }

        // The plus: an arm on each side of the central line, all in whole pixels.
        let arm = points(2)
        let corner = points(10)
        context.fill(CGRect(x: corner + arm, y: corner, width: line, height: 2 * arm + line))
        context.fill(CGRect(x: corner, y: corner + arm, width: 2 * arm + line, height: line))
    }

    private static func square(start: CGFloat, end: CGFloat, inner: CGFloat, radius: CGFloat) -> CGPath {
        let corners = [(start, start), (end, start), (end, inner), (inner, inner), (inner, end), (start, end)].map { CGPoint(x: $0.0, y: $0.1) }
        let path = CGMutablePath()
        path.move(to: CGPoint(x: (start + end) / 2, y: start))
        for index in 1...corners.count {
            // The inner corner stays square: rounding it only blurs it at this size.
            path.addArc(tangent1End: corners[index % corners.count], tangent2End: corners[(index + 1) % corners.count],
                        radius: index == 3 ? 0 : radius)
        }
        path.closeSubpath()
        return path
    }
}
