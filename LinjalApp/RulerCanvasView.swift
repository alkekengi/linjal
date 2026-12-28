import AppKit
import LinjalCore

@MainActor
final class RulerCanvasView: NSView {
    private struct GuideDrag {
        var guide: RulerGuide
        let isNew: Bool
        /// The ruler a new guide is coming from.
        var source: RulerSide?
        /// Distance between the pointer and the line when it was grabbed.
        let grabOffset: CGFloat
        var pointer: NSPoint
        var moved = false
        var overRuler = false
    }

    private let band: CGFloat = 20
    private let handleSize: CGFloat = 24
    private let borderGrip: CGFloat = 7
    private let dragThreshold: CGFloat = 4
    /// Room for the padlock in the label of a locked guide.
    private let lockSize: CGFloat = 10
    private var dragStart: NSPoint?
    private var startFrame: NSRect?
    private var resizing = false
    private var didDrag = false
    /// A press on an empty spot of a ruler, before it is clear whether it is a click or a drag.
    private var pendingPress: (side: RulerSide, start: NSPoint)?
    private var guideDrag: GuideDrag? {
        didSet {
            if oldValue?.guide.id != guideDrag?.guide.id {
                for drag in [oldValue, guideDrag].compactMap({ $0 }) { setNeedsDisplay(guideArea(drag.guide)) }
            }
            updateOverlay()
        }
    }
    private let dragLine = LineOverlayView()
    private let hoverTick = LineOverlayView()
    private let readout = ReadoutOverlayView()
    private var measurementStartPoint: NSPoint?
    private var draftMeasurement: RulerMeasurement? { didSet { needsDisplay = true } }
    var onAddMeasurement: ((RulerSide, Double, Double) -> Void)?
    var onRemoveMeasurement: ((UUID) -> Void)?
    var onColorMeasurement: ((UUID, Int) -> Void)?
    var onSelectGuide: ((UUID?) -> Void)?
    var onAddGuide: ((UUID, GuideAxis, Double) -> Void)?
    var onMoveGuide: ((UUID, Double) -> Void)?
    var onRemoveGuide: ((UUID) -> Void)?
    var onColorGuide: ((UUID, Int) -> Void)?
    var onToggleGuidesLocked: (() -> Void)?
    var settings = RulerSettings() {
        didSet {
            guard settings != oldValue else { return }
            needsDisplay = true
            updateOverlay()
        }
    }
    /// Name shown on a floating ruler, the same one the menu uses.
    var name: String? { didSet { needsDisplay = true } }
    /// Physical density of the display the ruler is on.
    var pointsPerMillimeter = DisplayContext.defaultPointsPerMillimeter {
        didSet { if pointsPerMillimeter != oldValue { needsDisplay = true } }
    }
    var mode: RulerMode = .screenPinned { didSet { needsDisplay = true } }
    var sides: Set<RulerSide> = [.top, .left] { didSet { needsDisplay = true } }
    var selectedGuideID: UUID? { didSet { needsDisplay = true } }
    var hoverPoint: NSPoint? { didSet { updateOverlay() } }
    private(set) var hoveredGuide: (id: UUID, point: NSPoint)?
    override var isFlipped: Bool { true }

    init() {
        super.init(frame: .zero)
        for view in [dragLine, hoverTick, readout] { addSubview(view) }
    }

    /// Blends the last drawing into the next one. The system does it on the graphics card: the view draws once.
    func fadeToCurrentContent() {
        let fade = CATransition()
        fade.type = .fade
        fade.duration = 0.18
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer?.add(fade, forKey: "reveal")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsDisplay = true
    }

    private var handle: NSRect {
        NSRect(x: bounds.maxX - handleSize, y: bounds.maxY - handleSize, width: handleSize, height: handleSize)
    }

    private func bandRect(_ side: RulerSide) -> NSRect {
        switch side {
        case .top: NSRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: band)
        case .bottom: NSRect(x: bounds.minX, y: bounds.maxY - band, width: bounds.width, height: band)
        case .left: NSRect(x: bounds.minX, y: bounds.minY, width: band, height: bounds.height)
        case .right: NSRect(x: bounds.maxX - band, y: bounds.minY, width: band, height: bounds.height)
        }
    }

    func side(at point: NSPoint) -> RulerSide? {
        guard bounds.contains(point) else { return nil }
        return RulerSide.allCases.first { sides.contains($0) && bandRect($0).contains(point) }
    }

    func acceptsMouse(at point: NSPoint) -> Bool {
        side(at: point) != nil || guide(at: point) != nil || measurement(at: point) != nil || (mode == .floating && (handle.contains(point) || isOnBorder(point)))
    }

    /// A tab next to the resize handle.
    private func nameRect(style: RulerThemeStyle) -> NSRect? {
        guard mode == .floating, let name else { return nil }
        let width = ceil((name as NSString).size(withAttributes: [.font: style.badgeFont]).width) + 14
        return NSRect(x: handle.minX - width - 4, y: handle.maxY - 18, width: width, height: 18)
    }

    /// A floating ruler can be moved by its name or its border, wherever no ruler runs along it.
    private func isOnBorder(_ point: NSPoint) -> Bool {
        if nameRect(style: RulerThemeStyle.style(for: settings.theme))?.contains(point) == true { return true }
        return bounds.contains(point) && !bounds.insetBy(dx: borderGrip, dy: borderGrip).contains(point) && side(at: point) == nil
    }

    var display: DisplayContext {
        DisplayContext(pixelsPerPoint: Double(window?.backingScaleFactor ?? 2), pointsPerMillimeter: pointsPerMillimeter)
    }

    private var badgeRects: [NSRect] {
        let horizontal = [RulerSide.top, .bottom].filter { sides.contains($0) }
        let vertical = [RulerSide.left, .right].filter { sides.contains($0) }
        if !horizontal.isEmpty && !vertical.isEmpty {
            return horizontal.flatMap { h in vertical.map { bandRect(h).intersection(bandRect($0)) } }
        }
        return RulerSide.allCases.filter { sides.contains($0) }.map { side in
            let rect = bandRect(side)
            return NSRect(x: rect.minX, y: rect.minY, width: band, height: band)
        }
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        didDrag = false
        pendingPress = nil
        guideDrag = nil
        resizing = mode == .floating && handle.contains(point)
        if mode == .floating && (resizing || isOnBorder(point) || badgeRects.contains(where: { $0.contains(point) })) {
            dragStart = NSEvent.mouseLocation
            startFrame = window?.frame
        } else {
            dragStart = nil
            startFrame = nil
            if let guide = guide(at: point) {
                let position = guide.axis == .horizontal ? point.y : point.x
                guideDrag = GuideDrag(guide: guide, isNew: false, grabOffset: position - band - guide.points, pointer: point)
                onSelectGuide?(guide.id)
            } else if let side = side(at: point) {
                onSelectGuide?(nil)
                if event.modifierFlags.contains(.shift) {
                    let position = rulerPosition(at: point, side: side)
                    measurementStartPoint = point
                    draftMeasurement = RulerMeasurement(id: UUID(), side: side, startPoints: position,
                                                        endPoints: position, colorIndex: settings.currentColor)
                } else {
                    pendingPress = (side, point)
                }
            }
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let guide = guide(at: point) { onSelectGuide?(guide.id) }
        guard let menu = contextMenu(at: point) else { return }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    func contextMenu(at point: NSPoint) -> NSMenu? {
        if let guide = guide(at: point) { return contextMenu(for: guide) }
        if let measurement = measurement(at: point) { return contextMenu(for: measurement) }
        return side(at: point) == nil ? nil : rulerMenu()
    }

    /// Locked guides let every click through, so the rulers are the place to unlock them.
    private func rulerMenu() -> NSMenu {
        let menu = NSMenu()
        let item = NSMenuItem(title: L("Lock Guides"), action: #selector(toggleGuidesLocked), keyEquivalent: "l")
        item.keyEquivalentModifierMask = [.option, .shift]
        item.state = settings.guidesLocked ? .on : .off
        item.target = self
        menu.addItem(item)
        return menu
    }

    @objc private func toggleGuidesLocked() { onToggleGuidesLocked?() }

    func contextMenu(for guide: RulerGuide) -> NSMenu {
        contextMenu(id: guide.id, colorIndex: guide.colorIndex, color: #selector(colorGuide(_:)),
                    removeTitle: L("Remove Guide"), remove: #selector(removeGuide(_:)))
    }

    func contextMenu(for measurement: RulerMeasurement) -> NSMenu {
        contextMenu(id: measurement.id, colorIndex: measurement.colorIndex, color: #selector(colorMeasurement(_:)),
                    removeTitle: L("Remove Measurement"), remove: #selector(removeMeasurement(_:)))
    }

    private func contextMenu(id: UUID, colorIndex: Int, color: Selector, removeTitle: String, remove: Selector) -> NSMenu {
        let menu = NSMenu()
        for (index, name) in RulerThemeStyle.guideColorNames.enumerated() {
            let item = NSMenuItem(title: name, action: color, keyEquivalent: "")
            item.image = RulerThemeStyle.swatch(index)
            item.state = index == colorIndex ? .on : .off
            item.tag = index
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: removeTitle, action: remove, keyEquivalent: ""))
        for item in menu.items {
            item.target = self
            item.representedObject = id
        }
        return menu
    }

    @objc private func colorGuide(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? UUID { onColorGuide?(id, sender.tag) }
    }

    @objc private func removeGuide(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? UUID { onRemoveGuide?(id) }
    }

    @objc private func colorMeasurement(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? UUID { onColorMeasurement?(id, sender.tag) }
    }

    @objc private func removeMeasurement(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? UUID { onRemoveMeasurement?(id) }
    }

    override func mouseDragged(with event: NSEvent) {
        let current = convert(event.locationInWindow, from: nil)
        if let pendingPress { resolve(pendingPress, at: current) }
        if guideDrag != nil {
            updateGuideDrag(at: current)
            return
        }
        if pendingPress != nil { return }
        if let start = measurementStartPoint, var draft = draftMeasurement {
            let point = convert(event.locationInWindow, from: nil)
            didDrag = didDrag || hypot(point.x - start.x, point.y - start.y) >= 3
            draft.endPoints = rulerPosition(at: point, side: draft.side)
            draftMeasurement = draft
            return
        }
        guard let start = dragStart, let frame = startFrame, let window else {
            didDrag = true
            return
        }
        let location = NSEvent.mouseLocation
        let dx = location.x - start.x
        let dy = location.y - start.y
        guard didDrag || hypot(dx, dy) >= 3 else { return }
        didDrag = true
        if resizing {
            let width = max(window.minSize.width, frame.width + dx)
            let height = max(window.minSize.height, frame.height - dy)
            window.setFrame(NSRect(x: frame.minX, y: frame.maxY - height, width: width, height: height), display: true)
        } else {
            window.setFrameOrigin(NSPoint(x: frame.minX + dx, y: frame.minY + dy))
        }
    }

    override func mouseUp(with event: NSEvent) {
        if let start = measurementStartPoint, let draft = draftMeasurement {
            let point = convert(event.locationInWindow, from: nil)
            let moved = didDrag || hypot(point.x - start.x, point.y - start.y) >= 3
            let end = rulerPosition(at: point, side: draft.side)
            draftMeasurement = nil
            measurementStartPoint = nil
            if moved {
                if end != draft.startPoints { onAddMeasurement?(draft.side, draft.startPoints, end) }
            } else {
                addGuide(crossing: draft.side, at: start)
            }
        }
        if let press = pendingPress {
            pendingPress = nil
            addGuide(crossing: press.side, at: press.start)
        }
        if guideDrag != nil {
            updateGuideDrag(at: convert(event.locationInWindow, from: nil))
            finishGuideDrag()
        }
        dragStart = nil
        startFrame = nil
    }

    /// Pulling out of a ruler makes a guide parallel to it; clicking or sliding along it makes one
    /// that crosses it at that number.
    private func resolve(_ press: (side: RulerSide, start: NSPoint), at point: NSPoint) {
        let parallel = inwardDepth(at: point, from: press.side) > band
        guard parallel || hypot(point.x - press.start.x, point.y - press.start.y) >= dragThreshold else { return }
        pendingPress = nil
        let axis = parallel ? parallelAxis(press.side) : crossingAxis(press.side)
        let guide = RulerGuide(id: UUID(), axis: axis, points: guidePosition(at: point, axis: axis),
                               colorIndex: settings.currentColor)
        guideDrag = GuideDrag(guide: guide, isNew: true, source: press.side, grabOffset: 0, pointer: point)
    }

    private func parallelAxis(_ side: RulerSide) -> GuideAxis {
        side == .top || side == .bottom ? .horizontal : .vertical
    }

    private func crossingAxis(_ side: RulerSide) -> GuideAxis {
        side == .top || side == .bottom ? .vertical : .horizontal
    }

    private func addGuide(crossing side: RulerSide, at point: NSPoint) {
        let axis = crossingAxis(side)
        onAddGuide?(UUID(), axis, guidePosition(at: point, axis: axis))
    }

    private func updateGuideDrag(at point: NSPoint) {
        guard var drag = guideDrag else { return }
        // A new guide that starts along the ruler turns parallel as soon as the pointer leaves it.
        if let source = drag.source, drag.guide.axis == crossingAxis(source), inwardDepth(at: point, from: source) > band {
            drag.guide = RulerGuide(id: drag.guide.id, axis: parallelAxis(source), points: 0, colorIndex: drag.guide.colorIndex)
        }
        let horizontal = drag.guide.axis == .horizontal
        if !drag.isNew, !drag.moved {
            let distance = horizontal ? point.y - drag.pointer.y : point.x - drag.pointer.x
            guard abs(distance) >= 2 else { return }
        }
        drag.moved = true
        drag.pointer = point
        drag.guide.points = guidePosition(at: point, axis: drag.guide.axis, grabOffset: drag.grabOffset)
        let rulers: [RulerSide] = horizontal ? [.top, .bottom] : [.left, .right]
        drag.overRuler = rulers.contains { settings.sides.contains($0) && inwardDepth(at: point, from: $0) < band }
        guideDrag = drag
    }

    private func finishGuideDrag() {
        guard let drag = guideDrag else { return }
        guideDrag = nil
        guard drag.moved else { return }
        let guide = drag.guide
        if drag.overRuler {
            if !drag.isNew { onRemoveGuide?(guide.id) }
        } else if drag.isNew {
            onAddGuide?(guide.id, guide.axis, guide.points)
        } else {
            onMoveGuide?(guide.id, guide.points)
            // A guide that was just placed looks like the others: only a click keeps it selected.
            onSelectGuide?(nil)
        }
    }

    func maximumGuidePosition(axis: GuideAxis) -> Double {
        max(0, (axis == .horizontal ? bounds.height : bounds.width) - band - 1)
    }

    /// Keeps a guide on the display, and on the steps of the unit when guides snap.
    func allowedGuidePosition(_ points: Double, axis: GuideAxis) -> Double {
        let maximum = maximumGuidePosition(axis: axis)
        return settings.guidesSnap
            ? RulerMath.snapped(points, unit: settings.unit, context: display, maximum: maximum)
            : min(max(points, 0), maximum)
    }

    /// Position on the ruler's scale, rounded to a whole device pixel or to a step of the unit.
    func guidePosition(at point: NSPoint, axis: GuideAxis, grabOffset: CGFloat = 0) -> Double {
        let scale = display.pixelsPerPoint
        let position = (axis == .horizontal ? point.y : point.x) - band - grabOffset
        return allowedGuidePosition(settings.guidesSnap ? position : (position * scale).rounded() / scale, axis: axis)
    }

    private func inwardDepth(at point: NSPoint, from side: RulerSide) -> CGFloat {
        switch side {
        case .top: point.y - bounds.minY
        case .bottom: bounds.maxY - point.y
        case .left: point.x - bounds.minX
        case .right: bounds.maxX - point.x
        }
    }

    func rulerPosition(at point: NSPoint, side: RulerSide) -> Double {
        let horizontal = side == .top || side == .bottom
        let axis = horizontal ? point.x : point.y
        let length = horizontal ? bounds.width : bounds.height
        return min(max(axis - band, 0), max(0, length - band))
    }

    override func scrollWheel(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard event.scrollingDeltaY != 0, side(at: point) != nil, let guide = guide(at: point) else { return }
        let step = RulerMath.precisionStep(for: settings.unit) * settings.unit.pointsPerUnit(display)
        let points = guide.points + (event.scrollingDeltaY > 0 ? step : -step)
        onMoveGuide?(guide.id, allowedGuidePosition(points, axis: guide.axis))
    }

    // MARK: Redrawing

    /// The line with its highlight and its number on the ruler.
    private func guideArea(_ guide: RulerGuide) -> NSRect {
        let offset = band + guide.points
        return guide.axis == .horizontal
            ? NSRect(x: bounds.minX, y: offset - 24, width: bounds.width, height: 48)
            : NSRect(x: offset - 48, y: bounds.minY, width: 96, height: bounds.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let scale = window?.backingScaleFactor ?? 2
        let display = display
        let style = RulerThemeStyle.style(for: settings.theme)
        style.bandBackground.withAlphaComponent(style.bandAlpha).setFill()
        for side in sides {
            let rect = bandRect(side)
            rect.fill()
        }

        context.setLineWidth(1 / scale)
        for side in RulerSide.allCases where sides.contains(side) && bandRect(side).intersects(dirtyRect) {
            drawTicks(context, side: side, dirtyRect: dirtyRect, display: display, scale: scale, style: style)
        }

        for measurement in settings.measurements { drawMeasurement(measurement, context: context, display: display, style: style) }
        if didDrag, let draftMeasurement { drawMeasurement(draftMeasurement, context: context, display: display, style: style) }
        let guides = visibleGuides.filter { guideArea($0).intersects(dirtyRect) }
        for guide in guides { drawGuideLine(guide, context: context, scale: scale, style: style) }
        for rect in badgeRects { drawBadge(in: rect, style: style) }
        for guide in guides { drawGuideLabel(guide, context: context, style: style) }

        if mode == .floating {
            // A dark hairline with a light one inside: visible on any background without a color of its own.
            for (inset, color) in [(CGFloat(0.5), NSColor.black.withAlphaComponent(0.35)), (1.5, .white.withAlphaComponent(0.45))] {
                color.setStroke()
                NSBezierPath(rect: bounds.insetBy(dx: inset, dy: inset)).stroke()
            }
            if let name, let rect = nameRect(style: style) {
                // Solid in every theme: the name has to be readable over anything.
                NSColor.windowBackgroundColor.withAlphaComponent(0.92).setFill()
                NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5).fill()
                let attributes: [NSAttributedString.Key: Any] = [.font: style.badgeFont, .foregroundColor: NSColor.labelColor]
                let size = (name as NSString).size(withAttributes: attributes)
                (name as NSString).draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2),
                                        withAttributes: attributes)
            }
            style.handleFill.setFill()
            NSBezierPath(roundedRect: handle, xRadius: 5, yRadius: 5).fill()
            context.setStrokeColor(style.handleStroke.cgColor)
            context.setLineWidth(1.5)
            for inset in stride(from: CGFloat(8), through: 16, by: 4) {
                line(context, from: NSPoint(x: handle.maxX - inset, y: handle.maxY - 5),
                     to: NSPoint(x: handle.maxX - 5, y: handle.maxY - inset))
            }
        }
    }

    // MARK: Guides

    /// The guide being dragged is shown by the overlay instead.
    private var visibleGuides: [RulerGuide] {
        settings.guidesHidden ? [] : settings.guides.filter { $0.id != guideDrag?.guide.id }
    }

    /// The guide whose line or ruler label is under the point, if guides can be edited.
    func guide(at point: NSPoint) -> RulerGuide? {
        guard !settings.guidesLocked, !settings.guidesHidden, bounds.contains(point) else { return nil }
        let onRuler = side(at: point) != nil
        return settings.guides.reversed().first { guide in
            if onRuler { return guideLabel(guide)?.rect.contains(point) == true }
            let position = guide.axis == .horizontal ? point.y : point.x
            return abs(position - band - guide.points) <= 3
        }
    }

    func hoverGuide(at point: NSPoint) {
        let id = guide(at: point)?.id
        guard id != nil || hoveredGuide != nil else { return }
        let previous = hoveredGuide
        hoveredGuide = id.map { ($0, point) }
        invalidateHover(previous)
    }

    func clearHoveredGuide() {
        guard hoveredGuide != nil else { return }
        let previous = hoveredGuide
        hoveredGuide = nil
        invalidateHover(previous)
    }

    private func invalidateHover(_ previous: (id: UUID, point: NSPoint)?) {
        updateOverlay()
        guard previous?.id != hoveredGuide?.id else { return }
        for id in [previous?.id, hoveredGuide?.id].compactMap({ $0 }) {
            if let guide = settings.guides.first(where: { $0.id == id }) { setNeedsDisplay(guideArea(guide)) }
        }
    }

    // MARK: Overlay

    private func updateOverlay() {
        let style = RulerThemeStyle.style(for: settings.theme)
        if let drag = guideDrag {
            hoverTick.hide()
            showDragLine(drag, style: style)
            if drag.moved {
                let text = drag.overRuler ? L("Remove") : "\(guideText(drag.guide)) \(settings.unit.symbol)"
                showReadout(text, near: drag.pointer, style: style)
            } else {
                readout.hide()
            }
            return
        }
        dragLine.hide()
        if let hoveredGuide, side(at: hoveredGuide.point) == nil,
           let guide = settings.guides.first(where: { $0.id == hoveredGuide.id }) {
            hoverTick.hide()
            showReadout("\(guideText(guide)) \(settings.unit.symbol)", near: hoveredGuide.point, style: style)
        } else if let hoverPoint, let side = side(at: hoverPoint), !badgeRects.contains(where: { $0.contains(hoverPoint) }) {
            showRulerReadout(at: hoverPoint, side: side, style: style)
        } else {
            hoverTick.hide()
            readout.hide()
        }
    }

    private func showDragLine(_ drag: GuideDrag, style: RulerThemeStyle) {
        let scale = display.pixelsPerPoint
        let offset = ((band + drag.guide.points) * scale).rounded() / scale
        dragLine.color = guideColor(drag.guide, style: style).withAlphaComponent(drag.overRuler ? 0.3 : 0.9)
        dragLine.show(at: drag.guide.axis == .horizontal
            ? NSRect(x: bounds.minX, y: offset, width: bounds.width, height: 1)
            : NSRect(x: offset, y: bounds.minY, width: 1, height: bounds.height))
    }

    private func showReadout(_ text: String, near point: NSPoint, style: RulerThemeStyle) {
        let size = readout.set(text: text, font: style.badgeFont, textColor: .white,
                               background: .black.withAlphaComponent(0.8))
        showReadout(size: size, at: NSPoint(x: point.x + 14, y: point.y + 14))
    }

    private func showReadout(size: NSSize, at origin: NSPoint) {
        readout.show(at: NSRect(x: min(max(origin.x, bounds.minX), bounds.maxX - size.width).rounded(),
                                y: min(max(origin.y, bounds.minY), bounds.maxY - size.height).rounded(),
                                width: size.width, height: size.height))
    }

    private func showRulerReadout(at point: NSPoint, side: RulerSide, style: RulerThemeStyle) {
        let horizontal = side == .top || side == .bottom
        let ruler = bandRect(side)
        let value = RulerMath.value(at: horizontal ? point.x : point.y, unit: settings.unit, context: display, zeroInset: band)
        let text = "\(RulerMath.format(value, step: RulerMath.precisionStep(for: settings.unit))) \(settings.unit.symbol)"
        let size = readout.set(text: text, font: style.badgeFont, textColor: .white,
                               background: .black.withAlphaComponent(0.8))
        // Next to the ruler rather than on it, so that it never covers the numbers.
        let origin = switch side {
        case .top: NSPoint(x: point.x + 6, y: ruler.maxY + 4)
        case .bottom: NSPoint(x: point.x + 6, y: ruler.minY - size.height - 4)
        case .left: NSPoint(x: ruler.maxX + 4, y: point.y + 6)
        case .right: NSPoint(x: ruler.minX - size.width - 4, y: point.y + 6)
        }
        showReadout(size: size, at: origin)
        let thickness = 1 / display.pixelsPerPoint
        hoverTick.color = style.tickColor
        hoverTick.show(at: horizontal ? NSRect(x: point.x, y: ruler.minY, width: thickness, height: band)
            : NSRect(x: ruler.minX, y: point.y, width: band, height: thickness))
    }

    private func guideColor(_ guide: RulerGuide, style: RulerThemeStyle) -> NSColor {
        let colors = style.guideColors
        return colors[((guide.colorIndex % colors.count) + colors.count) % colors.count]
    }

    private func guideText(_ guide: RulerGuide) -> String {
        RulerMath.guideText(RulerConversion.value(guide.points, settings.unit, display), unit: settings.unit)
    }

    private func drawGuideLine(_ guide: RulerGuide, context: CGContext, scale: CGFloat, style: RulerThemeStyle) {
        let offset = ((band + guide.points) * scale).rounded() / scale
        let horizontal = guide.axis == .horizontal
        let length = horizontal ? bounds.height : bounds.width
        guard offset.isFinite, offset < length else { return }
        let color = guideColor(guide, style: style).withAlphaComponent(0.9)
        let active = guide.id == selectedGuideID || guide.id == hoveredGuide?.id
        func strip(_ start: CGFloat, _ thickness: CGFloat) -> NSRect {
            horizontal ? NSRect(x: bounds.minX, y: start, width: bounds.width, height: thickness)
                : NSRect(x: start, y: bounds.minY, width: thickness, height: bounds.height)
        }
        context.saveGState()
        for side in sides {
            context.addRect(bounds)
            context.addRect(bandRect(side))
            context.clip(using: .evenOdd)
        }
        if active {
            context.setFillColor(color.withAlphaComponent(0.25).cgColor)
            context.fill(strip(offset - 1, 3))
        }
        context.setFillColor(color.cgColor)
        context.fill(strip(offset, 1))
        context.restoreGState()
    }

    /// The guide's position, written on the ruler that measures it.
    private func guideLabel(_ guide: RulerGuide) -> (text: String, rect: NSRect)? {
        let horizontal = guide.axis == .horizontal
        let candidates: [RulerSide] = horizontal ? [.left, .right] : [.top, .bottom]
        let offset = band + guide.points
        guard let side = candidates.first(where: { sides.contains($0) }), offset.isFinite,
              offset < (horizontal ? bounds.height : bounds.width) else { return nil }
        let text = guideText(guide)
        let font = RulerThemeStyle.style(for: settings.theme).guideFont
        let size = (text as NSString).size(withAttributes: [.font: font])
        let ruler = bandRect(side)
        // The padlock goes before the number, or above it on the side rulers, which are narrow.
        let lock = settings.guidesLocked ? lockSize : 0
        let width = horizontal ? ruler.width : size.width + 8 + lock
        let height = min(size.height + 4 + (horizontal ? lock : 0), ruler.height)
        let x = horizontal ? ruler.minX : min(max(ruler.minX, offset - width / 2), ruler.maxX - width)
        let y = horizontal ? min(max(ruler.minY, offset - height / 2), ruler.maxY - height) : ruler.midY - height / 2
        return (text, NSRect(x: x, y: y, width: width, height: height))
    }

    private func drawGuideLabel(_ guide: RulerGuide, context: CGContext, style: RulerThemeStyle) {
        guard let label = guideLabel(guide) else { return }
        let color = guideColor(guide, style: style)
        let path = NSBezierPath(roundedRect: label.rect.insetBy(dx: 1, dy: 1), xRadius: 4, yRadius: 4)
        style.guideBackground.setFill()
        path.fill()
        color.setStroke()
        path.lineWidth = guide.id == selectedGuideID ? 2 : 1
        path.stroke()
        var room = label.rect
        if settings.guidesLocked {
            let side = guide.axis == .horizontal
            let lock = side ? NSRect(x: room.minX, y: room.minY + 2, width: room.width, height: lockSize)
                : NSRect(x: room.minX + 3, y: room.minY, width: lockSize, height: room.height)
            drawSymbol("lock.fill", description: L("Lock Guides"), size: 7, in: lock, color: .labelColor)
            room = side ? NSRect(x: room.minX, y: room.minY + lockSize, width: room.width, height: room.height - lockSize)
                : NSRect(x: room.minX + lockSize, y: room.minY, width: room.width - lockSize, height: room.height)
        }
        // The side rulers are narrow: shrink long numbers instead of cutting them.
        var font = style.guideFont
        var size = (label.text as NSString).size(withAttributes: [.font: font])
        let available = room.width - 4
        if size.width > available {
            font = NSFont(descriptor: font.fontDescriptor, size: font.pointSize * available / size.width) ?? font
            size = (label.text as NSString).size(withAttributes: [.font: font])
        }
        (label.text as NSString).draw(at: NSPoint(x: room.midX - size.width / 2, y: room.midY - size.height / 2),
                                      withAttributes: [.font: font, .foregroundColor: NSColor.labelColor])
    }

    private func drawSymbol(_ name: String, description: String, size: CGFloat, in rect: NSRect, color: NSColor) {
        let configuration = NSImage.SymbolConfiguration(pointSize: size, weight: .medium).applying(.init(paletteColors: [color]))
        guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: description)?.withSymbolConfiguration(configuration) else { return }
        symbol.draw(in: NSRect(x: rect.midX - symbol.size.width / 2, y: rect.midY - symbol.size.height / 2,
                               width: symbol.size.width, height: symbol.size.height),
                    from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    private func drawBadge(in rect: NSRect, style: RulerThemeStyle) {
        style.badgeBackground.setFill()
        rect.fill()
        if mode == .floating {
            // Here the corner is a handle: show that it moves the ruler.
            drawSymbol("arrow.up.and.down.and.arrow.left.and.right", description: L("Move"), size: 10, in: rect, color: style.labelColor)
            return
        }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: style.badgeFont,
            .foregroundColor: style.labelColor
        ]
        (settings.unit.symbol as NSString).draw(at: NSPoint(x: rect.minX + 4, y: rect.minY + 2), withAttributes: attributes)
    }

    private func measurementRect(_ measurement: RulerMeasurement) -> NSRect? {
        guard sides.contains(measurement.side), measurement.startPoints.isFinite, measurement.endPoints.isFinite else { return nil }
        let horizontal = measurement.side == .top || measurement.side == .bottom
        let start = band + min(measurement.startPoints, measurement.endPoints)
        let end = band + max(measurement.startPoints, measurement.endPoints)
        guard start.isFinite, end.isFinite, end > start else { return nil }
        let rect = horizontal
            ? NSRect(x: start, y: bounds.minY, width: end - start, height: bounds.height)
            : NSRect(x: bounds.minX, y: start, width: bounds.width, height: end - start)
        guard rect.intersects(bounds) else { return nil }
        return rect
    }

    /// Only the stretch of ruler and the number react: the rest of the band lets clicks through.
    func measurement(at point: NSPoint) -> RulerMeasurement? {
        guard bounds.contains(point) else { return nil }
        let side = side(at: point)
        return settings.measurements.reversed().first { measurement in
            if let side { return side == measurement.side && measurementRect(measurement)?.contains(point) == true }
            return measurementLabel(measurement)?.rect.contains(point) == true
        }
    }

    /// The length, next to the ruler it was measured on.
    func measurementLabel(_ measurement: RulerMeasurement) -> (text: String, rect: NSRect)? {
        guard let area = measurementRect(measurement)?.intersection(bounds) else { return nil }
        let value = RulerConversion.value(abs(measurement.endPoints - measurement.startPoints), settings.unit, display)
        let text = "\(RulerMath.format(value, step: RulerMath.precisionStep(for: settings.unit))) \(settings.unit.symbol)"
        let textSize = (text as NSString).size(withAttributes: [.font: RulerThemeStyle.style(for: settings.theme).badgeFont])
        let size = NSSize(width: textSize.width + 8, height: textSize.height + 4)
        let gap = band + 6
        let origin = switch measurement.side {
        case .top: NSPoint(x: area.midX - size.width / 2, y: bounds.minY + gap)
        case .bottom: NSPoint(x: area.midX - size.width / 2, y: bounds.maxY - gap - size.height)
        case .left: NSPoint(x: bounds.minX + gap, y: area.midY - size.height / 2)
        case .right: NSPoint(x: bounds.maxX - gap - size.width, y: area.midY - size.height / 2)
        }
        return (text, NSRect(x: min(max(origin.x, bounds.minX), bounds.maxX - size.width),
                             y: min(max(origin.y, bounds.minY), bounds.maxY - size.height),
                             width: size.width, height: size.height))
    }

    private func drawMeasurement(_ measurement: RulerMeasurement, context: CGContext,
                                  display: DisplayContext, style: RulerThemeStyle) {
        guard let rect = measurementRect(measurement) else { return }
        let colors = style.guideColors
        let color = colors[((measurement.colorIndex % colors.count) + colors.count) % colors.count]
        guard let (string, label) = measurementLabel(measurement) else { return }
        let text = string as NSString
        let attributes: [NSAttributedString.Key: Any] = [.font: style.badgeFont, .foregroundColor: NSColor.labelColor]

        context.saveGState()
        context.clip(to: bounds)
        context.setFillColor(color.withAlphaComponent(0.18).cgColor)
        context.fill(rect)
        context.setStrokeColor(color.withAlphaComponent(0.75).cgColor)
        context.setLineWidth(1.5)
        context.stroke(rect)
        let path = NSBezierPath(roundedRect: label, xRadius: 4, yRadius: 4)
        NSColor.windowBackgroundColor.withAlphaComponent(0.95).setFill()
        path.fill()
        color.withAlphaComponent(0.75).setStroke()
        path.lineWidth = 1
        path.stroke()
        text.draw(at: NSPoint(x: label.minX + 4, y: label.minY + 2), withAttributes: attributes)
        context.restoreGState()
    }

    private func drawTicks(_ context: CGContext, side: RulerSide, dirtyRect: NSRect, display: DisplayContext, scale: CGFloat, style: RulerThemeStyle) {
        let horizontal = side == .top || side == .bottom
        let rect = bandRect(side)
        let length = horizontal ? bounds.width : bounds.height
        let ticks = RulerMath.ticks(lengthInPoints: length, unit: settings.unit,
                                    context: display, zeroInset: band)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: style.font,
            .foregroundColor: style.labelColor
        ]
        context.saveGState()
        context.clip(to: rect)
        context.setLineWidth(1 / scale)
        context.setStrokeColor(style.separatorColor.cgColor)
        let inner = side == .top ? rect.maxY : side == .bottom ? rect.minY : side == .left ? rect.maxX : rect.minX
        if horizontal {
            line(context, from: NSPoint(x: rect.minX, y: snap(inner, scale)), to: NSPoint(x: rect.maxX, y: snap(inner, scale)))
        } else {
            line(context, from: NSPoint(x: snap(inner, scale), y: rect.minY), to: NSPoint(x: snap(inner, scale), y: rect.maxY))
        }
        context.setLineWidth(style.tickLineWidth / scale)
        let visible = horizontal ? (dirtyRect.minX - 60)...(dirtyRect.maxX + 10) : (dirtyRect.minY - 20)...(dirtyRect.maxY + 10)
        for tick in ticks where visible.contains(tick.offsetInPoints) {
            context.setStrokeColor((tick.kind == .major ? style.tickColor : style.minorTickColor).cgColor)
            let offset = snap(tick.offsetInPoints, scale)
            let tickLength = tick.kind == .major ? style.majorTickLength : style.minorTickLength
            switch side {
            case .top, .bottom:
                let edge = side == .top ? rect.minY : rect.maxY
                let end = edge + (side == .top ? tickLength : -tickLength)
                line(context, from: NSPoint(x: offset, y: edge), to: NSPoint(x: offset, y: end))
                if let label = tick.label {
                    (label as NSString).draw(at: NSPoint(x: offset + 2, y: side == .top ? rect.minY + 7 : rect.minY + 1), withAttributes: attributes)
                }
            case .left, .right:
                let edge = side == .left ? rect.minX : rect.maxX
                let end = edge + (side == .left ? tickLength : -tickLength)
                line(context, from: NSPoint(x: edge, y: offset), to: NSPoint(x: end, y: offset))
                if let label = tick.label {
                    let text = label as NSString
                    var attributes = attributes
                    let width = text.size(withAttributes: attributes).width
                    if width > rect.width - 2 {
                        attributes[.font] = NSFont(descriptor: style.font.fontDescriptor,
                                                   size: style.font.pointSize * (rect.width - 2) / width)
                    }
                    let x = side == .left ? rect.minX + 1 : max(rect.minX + 1, rect.maxX - text.size(withAttributes: attributes).width - 1)
                    text.draw(at: NSPoint(x: x, y: offset + 2), withAttributes: attributes)
                }
            }
        }
        context.restoreGState()
    }

    private func snap(_ value: CGFloat, _ scale: CGFloat) -> CGFloat {
        (floor(value * scale) + 0.5) / scale
    }

    private func line(_ context: CGContext, from: NSPoint, to: NSPoint) {
        context.move(to: from)
        context.addLine(to: to)
        context.strokePath()
    }

}
