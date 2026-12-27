import AppKit

/// What follows the pointer lives in small views of its own. Drawing it in the ruler's canvas would make
/// macOS synchronize a screen-sized image on every mouse move.
class OverlayView: NSView {
    init() {
        super.init(frame: .zero)
        wantsLayer = true
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(at frame: NSRect) {
        if self.frame != frame { self.frame = frame }
        if isHidden { isHidden = false }
    }

    func hide() {
        if !isHidden { isHidden = true }
    }
}

final class LineOverlayView: OverlayView {
    var color = NSColor.clear { didSet { if color != oldValue { needsDisplay = true } } }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.backgroundColor = color.cgColor }
}

final class ReadoutOverlayView: OverlayView {
    private var text = ""
    private var font = NSFont.systemFont(ofSize: 10)
    private var textColor = NSColor.white
    private var background = NSColor.black
    private let padding = NSSize(width: 6, height: 3)

    /// Returns the size the text needs.
    func set(text: String, font: NSFont, textColor: NSColor, background: NSColor) -> NSSize {
        if text != self.text || font != self.font || textColor != self.textColor || background != self.background {
            self.text = text
            self.font = font
            self.textColor = textColor
            self.background = background
            needsDisplay = true
        }
        let size = (text as NSString).size(withAttributes: [.font: font])
        return NSSize(width: ceil(size.width) + padding.width * 2, height: ceil(size.height) + padding.height * 2)
    }

    override func draw(_ dirtyRect: NSRect) {
        background.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 5, yRadius: 5).fill()
        (text as NSString).draw(at: NSPoint(x: padding.width, y: padding.height),
                                withAttributes: [.font: font, .foregroundColor: textColor])
    }
}
