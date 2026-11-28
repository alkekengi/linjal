import AppKit
import RulerCore

@MainActor
final class RulerCanvasView: NSView {
    private struct MarkerDrag {
        enum Direction {
            case pending(start: NSPoint)
            case alongRuler
            case intoCanvas
        }

        let id: UUID
        var direction: Direction
    }

    private let band: CGFloat = 20
    private let handleSize: CGFloat = 24
    private let markerDragThreshold: CGFloat = 6
    private var dragStart: NSPoint?
    private var startFrame: NSRect?
    private var resizing = false
    private var didDrag = false
    private var markerDrag: MarkerDrag? { didSet { needsDisplay = true } }
    private var markerExtents: [UUID: CGFloat] = [:]
    private var measurementStartPoint: NSPoint?
    private var draftMeasurement: RulerMeasurement? { didSet { needsDisplay = true } }
    var onAddMarker: ((RulerSide, Double) -> UUID?)?
    var onAddMeasurement: ((RulerSide, Double, Double) -> Void)?
    var onRemoveMeasurement: ((UUID) -> Void)?
    var onSelectMarker: ((UUID?) -> Void)?
    var onMoveMarker: ((UUID, Double) -> Void)?
    var settings = RulerSettings() {
        didSet {
            if !markerExtents.isEmpty, settings.markers.count < oldValue.markers.count {
                let markerIDs = Set(settings.markers.map(\.id))
                markerExtents = markerExtents.filter { markerIDs.contains($0.key) }
            }
            needsDisplay = true
        }
    }
    var mode: RulerMode = .screenPinned { didSet { needsDisplay = true } }
    var sides: Set<RulerSide> = [.top, .left] { didSet { needsDisplay = true } }
    var selectedMarkerID: UUID? { didSet { needsDisplay = true } }
    var hoverPoint: NSPoint? { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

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

    func side(at point: NSPoint, axis: RuleAxis) -> RulerSide? {
        guard bounds.contains(point) else { return nil }
        let candidates: [RulerSide] = axis == .horizontal ? [.top, .bottom] : [.left, .right]
        return candidates.first { settings.sides.contains($0) && bandRect($0).contains(point) }
    }

    func acceptsMouse(at point: NSPoint) -> Bool {
        side(at: point) != nil || measurement(at: point) != nil || (mode == .floating && handle.contains(point))
    }

    private var display: DisplayContext {
        DisplayContext(pixelsPerPoint: Double(window?.backingScaleFactor ?? 2))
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
        markerDrag = nil
        resizing = mode == .floating && handle.contains(point)
        if mode == .floating && (resizing || badgeRects.contains(where: { $0.contains(point) })) {
            dragStart = NSEvent.mouseLocation
            startFrame = window?.frame
        } else {
            dragStart = nil
            startFrame = nil
            guard let side = side(at: point) else { return }
            if let marker = marker(at: point) {
                markerDrag = MarkerDrag(id: marker.id, direction: .alongRuler)
                onSelectMarker?(marker.id)
            } else {
                let position = markerPosition(at: point, side: side)
                if event.modifierFlags.contains(.shift) {
                    onSelectMarker?(nil)
                    measurementStartPoint = point
                    draftMeasurement = RulerMeasurement(id: UUID(), side: side, startPoints: position,
                                                        endPoints: position, colorIndex: settings.measurements.count % 6)
                } else {
                    let id = onAddMarker?(side, position)
                    markerDrag = id.map { MarkerDrag(id: $0, direction: .pending(start: point)) }
                    onSelectMarker?(id)
                }
            }
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let measurement = measurement(at: point) else { return }
        onRemoveMeasurement?(measurement.id)
    }

    override func mouseDragged(with event: NSEvent) {
        if markerDrag != nil {
            updateMarkerDrag(at: convert(event.locationInWindow, from: nil))
            return
        }
        if let start = measurementStartPoint, var draft = draftMeasurement {
            let point = convert(event.locationInWindow, from: nil)
            didDrag = didDrag || hypot(point.x - start.x, point.y - start.y) >= 3
            draft.endPoints = markerPosition(at: point, side: draft.side)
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
            let end = markerPosition(at: point, side: draft.side)
            draftMeasurement = nil
            measurementStartPoint = nil
            if moved {
                if end != draft.startPoints { onAddMeasurement?(draft.side, draft.startPoints, end) }
            } else {
                let id = onAddMarker?(draft.side, draft.startPoints)
                onSelectMarker?(id)
            }
        }
        switch markerDrag?.direction {
        case .pending, .intoCanvas:
            updateMarkerDrag(at: convert(event.locationInWindow, from: nil), finishing: true)
        case .alongRuler, nil:
            break
        }
        markerDrag = nil
        dragStart = nil
        startFrame = nil
    }

    private func updateMarkerDrag(at point: NSPoint, finishing: Bool = false) {
        guard var drag = markerDrag,
              let marker = settings.markers.first(where: { $0.id == drag.id }) else { return }
        let side = marker.side
        let horizontal = side == .top || side == .bottom
        let depth = inwardDepth(at: point, from: side)
        if case .pending(let start) = drag.direction {
            let along = abs(horizontal ? point.x - start.x : point.y - start.y)
            let inward = depth - inwardDepth(at: start, from: side)
            if inward >= markerDragThreshold, inward > along, depth > band {
                drag.direction = .intoCanvas
            } else if (along >= markerDragThreshold && along >= inward) || (finishing && along > 0) {
                drag.direction = .alongRuler
            } else {
                return
            }
            markerDrag = drag
        }

        if case .intoCanvas = drag.direction {
            let length = horizontal ? bounds.height : bounds.width
            markerExtents[marker.id] = min(max(depth, 0), length)
            needsDisplay = true
        } else {
            let position = markerPosition(at: point, side: side)
            onMoveMarker?(marker.id, position - marker.points)
        }
    }

    private func inwardDepth(at point: NSPoint, from side: RulerSide) -> CGFloat {
        switch side {
        case .top: point.y - bounds.minY
        case .bottom: bounds.maxY - point.y
        case .left: point.x - bounds.minX
        case .right: bounds.maxX - point.x
        }
    }

    func markerPosition(at point: NSPoint, side: RulerSide) -> Double {
        let horizontal = side == .top || side == .bottom
        let axis = horizontal ? point.x : point.y
        let length = horizontal ? bounds.width : bounds.height
        return min(max(axis - band, 0), max(0, length - band))
    }

    override func scrollWheel(with event: NSEvent) {
        moveMarker(at: convert(event.locationInWindow, from: nil), scrollDelta: event.scrollingDeltaY)
    }

    private func moveMarker(at point: NSPoint, scrollDelta: CGFloat) {
        guard scrollDelta != 0, let marker = marker(at: point), let offset = markerOffset(marker),
              markerLabel(marker, offset: offset, display: display).1.contains(point) else { return }
        let step = RulerMath.precisionStep(for: settings.unit)
        let delta = (scrollDelta > 0 ? 1 : -1) * step * settings.unit.pointsPerUnit(display)
        let horizontal = marker.side == .top || marker.side == .bottom
        let length = horizontal ? bounds.width : bounds.height
        let maximum = max(0, length - band)
        let position = min(max(marker.points + delta, 0), maximum)
        onMoveMarker?(marker.id, position - marker.points)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let scale = window?.backingScaleFactor ?? 2
        let display = DisplayContext(pixelsPerPoint: scale)
        let style = RulerThemeStyle.style(for: settings.theme)
        style.bandBackground.withAlphaComponent(style.bandAlpha).setFill()
        for side in sides {
            let rect = bandRect(side)
            if style.useRoundedBands {
                NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10).fill()
            } else {
                rect.fill()
            }
        }

        context.setLineWidth(1 / scale)
        for side in RulerSide.allCases where sides.contains(side) {
            drawTicks(context, side: side, display: display, scale: scale, style: style)
        }

        for measurement in settings.measurements { drawMeasurement(measurement, context: context, display: display, style: style) }
        if didDrag, let draftMeasurement { drawMeasurement(draftMeasurement, context: context, display: display, style: style) }
        for rect in badgeRects { drawBadge(in: rect, style: style) }
        drawMarkers(context, display: display, style: style)

        if mode == .floating {
            style.handleFill.setFill()
            let radius: CGFloat = settings.theme == .apple || style.useRoundedBands ? 5 : 0
            NSBezierPath(roundedRect: handle, xRadius: radius, yRadius: radius).fill()
            context.setStrokeColor(style.handleStroke.cgColor)
            context.setLineWidth(1.5)
            for inset in stride(from: CGFloat(8), through: 16, by: 4) {
                line(context, from: NSPoint(x: handle.maxX - inset, y: handle.maxY - 5),
                     to: NSPoint(x: handle.maxX - 5, y: handle.maxY - inset))
            }
        }
        drawHover(context, display: display, scale: scale, style: style)
    }

    private func drawHover(_ context: CGContext, display: DisplayContext, scale: CGFloat, style: RulerThemeStyle) {
        guard let point = hoverPoint, let side = side(at: point),
              !badgeRects.contains(where: { $0.contains(point) }) else { return }
        let horizontal = side == .top || side == .bottom
        let axis = horizontal ? point.x : point.y
        let value = RulerMath.value(at: axis, unit: settings.unit,
                                    context: display, zeroInset: band)
        let step = RulerMath.precisionStep(for: settings.unit)
        let text = "\(RulerMath.format(value, step: step)) \(settings.unit.symbol)" as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: style.badgeFont,
            .foregroundColor: style.labelColor
        ]
        let textSize = text.size(withAttributes: attributes)
        let size = NSSize(width: min(textSize.width + 8, bounds.width),
                          height: min(textSize.height + 4, bounds.height))
        let bandBounds = bandRect(side)
        var x = horizontal ? point.x + 6 : (side == .left ? bandBounds.minX + 4 : bandBounds.maxX - size.width - 4)
        var y = horizontal ? bandBounds.midY - size.height / 2 : point.y + 6
        x = min(max(x, bounds.minX), bounds.maxX - size.width)
        y = min(max(y, bounds.minY), bounds.maxY - size.height)
        var capsule = NSRect(x: x, y: y, width: size.width, height: size.height)
        for badge in badgeRects where capsule.intersects(badge) {
            if horizontal {
                capsule.origin.x = point.x < badge.midX ? badge.minX - size.width : badge.maxX
                capsule.origin.x = min(max(capsule.minX, bounds.minX), bounds.maxX - size.width)
            } else {
                capsule.origin.y = point.y < badge.midY ? badge.minY - size.height : badge.maxY
                capsule.origin.y = min(max(capsule.minY, bounds.minY), bounds.maxY - size.height)
            }
        }

        context.saveGState()
        context.addRect(bounds)
        for badge in badgeRects { context.addRect(badge) }
        context.clip(using: .evenOdd)
        context.setStrokeColor(style.tickColor.cgColor)
        context.setLineWidth(1 / scale)
        if horizontal {
            line(context, from: NSPoint(x: axis, y: bandBounds.minY), to: NSPoint(x: axis, y: bandBounds.maxY))
        } else {
            line(context, from: NSPoint(x: bandBounds.minX, y: axis), to: NSPoint(x: bandBounds.maxX, y: axis))
        }
        style.badgeBackground.setFill()
        NSBezierPath(roundedRect: capsule, xRadius: size.height / 2, yRadius: size.height / 2).fill()
        text.draw(at: NSPoint(x: capsule.minX + 4, y: capsule.minY + 2), withAttributes: attributes)
        context.restoreGState()
    }

    private func drawBadge(in rect: NSRect, style: RulerThemeStyle) {
        style.badgeBackground.setFill()
        if style.useRoundedBands {
            NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8).fill()
        } else {
            rect.fill()
        }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: style.badgeFont,
            .foregroundColor: style.labelColor
        ]
        (settings.unit.symbol as NSString).draw(at: NSPoint(x: rect.minX + 4, y: rect.minY + 2), withAttributes: attributes)
    }

    private func markerOffset(_ marker: RulerMarker) -> CGFloat? {
        guard sides.contains(marker.side) else { return nil }
        let length = marker.side == .top || marker.side == .bottom ? bounds.width : bounds.height
        let offset = band + marker.points
        guard offset.isFinite, offset >= band, offset <= length else { return nil }
        return offset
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

    private func measurement(at point: NSPoint) -> RulerMeasurement? {
        guard bounds.contains(point) else { return nil }
        for measurement in settings.measurements.reversed() {
            guard let rect = measurementRect(measurement), rect.contains(point) else { continue }
            return measurement
        }
        return nil
    }

    private func drawMeasurement(_ measurement: RulerMeasurement, context: CGContext,
                                  display: DisplayContext, style: RulerThemeStyle) {
        guard let rect = measurementRect(measurement) else { return }
        let colors = style.markerColors
        let color = colors[((measurement.colorIndex % colors.count) + colors.count) % colors.count]
        let value = RulerConversion.value(abs(measurement.endPoints - measurement.startPoints), settings.unit, display)
        let text = "\(RulerMath.format(value, step: RulerMath.precisionStep(for: settings.unit))) \(settings.unit.symbol)" as NSString
        let attributes: [NSAttributedString.Key: Any] = [.font: style.badgeFont, .foregroundColor: style.labelColor]
        let textSize = text.size(withAttributes: attributes)
        let size = NSSize(width: min(textSize.width + 8, bounds.width), height: min(textSize.height + 4, bounds.height))
        let visible = rect.intersection(bounds)
        let x = min(max(visible.midX - size.width / 2, bounds.minX), bounds.maxX - size.width)
        let y = min(max(visible.midY - size.height / 2, bounds.minY), bounds.maxY - size.height)
        let label = NSRect(x: x, y: y, width: size.width, height: size.height)

        context.saveGState()
        context.clip(to: bounds)
        context.setFillColor(color.withAlphaComponent(0.18).cgColor)
        context.fill(rect)
        context.setStrokeColor(color.withAlphaComponent(0.75).cgColor)
        context.setLineWidth(1.5)
        context.stroke(rect)
        let path = NSBezierPath(roundedRect: label, xRadius: 4, yRadius: 4)
        style.badgeBackground.setFill()
        path.fill()
        color.withAlphaComponent(0.75).setStroke()
        path.lineWidth = 1
        path.stroke()
        text.draw(at: NSPoint(x: label.minX + 4, y: label.minY + 2), withAttributes: attributes)
        context.restoreGState()
    }

    private func markerLabel(_ marker: RulerMarker, offset: CGFloat, display: DisplayContext) -> (String, NSRect) {
        let value = RulerConversion.value(marker.points, settings.unit, display)
        let step = RulerMath.majorStepValue(unit: settings.unit, context: display)
        let precisionStep = abs(value - value.rounded()) < 0.0005 ? step : min(step, 0.001)
        let text = RulerMath.format(value, step: precisionStep)
        let font = RulerThemeStyle.style(for: settings.theme).markerFont
        let size = (text as NSString).size(withAttributes: [.font: font])
        let rect = bandRect(marker.side)
        let width = min(size.width + 8, rect.width)
        let height = min(size.height + 4, rect.height)
        let horizontal = marker.side == .top || marker.side == .bottom
        let x = horizontal ? min(max(rect.minX, offset - width / 2), rect.maxX - width) : rect.minX + (rect.width - width) / 2
        let y = horizontal ? rect.minY + (rect.height - height) / 2 : min(max(rect.minY, offset - height / 2), rect.maxY - height)
        return (text, NSRect(x: x, y: y, width: width, height: height))
    }

    private func marker(at point: NSPoint) -> RulerMarker? {
        guard let side = side(at: point) else { return nil }
        for marker in settings.markers.reversed() {
            guard marker.side == side, let offset = markerOffset(marker) else { continue }
            let label = markerLabel(marker, offset: offset, display: display).1
            let horizontal = marker.side == .top || marker.side == .bottom
            if label.contains(point) || abs((horizontal ? point.x : point.y) - offset) <= 4 { return marker }
        }
        return nil
    }

    private func drawMarkers(_ context: CGContext, display: DisplayContext, style: RulerThemeStyle) {
        for marker in settings.markers {
            guard let offset = markerOffset(marker) else { continue }
            let colors = style.markerColors
            let color = colors[((marker.colorIndex % colors.count) + colors.count) % colors.count]
            let horizontal = marker.side == .top || marker.side == .bottom
            let length = horizontal ? bounds.height : bounds.width
            var extent = min(markerExtents[marker.id] ?? length, length)
            if let drag = markerDrag, drag.id == marker.id, case .pending = drag.direction {
                extent = min(band, length)
            }
            context.saveGState()
            context.addRect(bounds)
            for rect in badgeRects { context.addRect(rect) }
            context.clip(using: .evenOdd)
            context.setStrokeColor(color.withAlphaComponent(0.75).cgColor)
            context.setLineWidth(1.5)
            if horizontal {
                let start = marker.side == .top ? bounds.minY : bounds.maxY
                let end = marker.side == .top ? start + extent : start - extent
                line(context, from: NSPoint(x: offset, y: start), to: NSPoint(x: offset, y: end))
            } else {
                let start = marker.side == .left ? bounds.minX : bounds.maxX
                let end = marker.side == .left ? start + extent : start - extent
                line(context, from: NSPoint(x: start, y: offset), to: NSPoint(x: end, y: offset))
            }
            let (text, rect) = markerLabel(marker, offset: offset, display: display)
            context.clip(to: bandRect(marker.side))
            style.markerBackground.setFill()
            let radius: CGFloat = settings.theme == .apple || style.useRoundedBands ? 4 : 0
            let labelPath = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: radius, yRadius: radius)
            labelPath.fill()
            if marker.id == selectedMarkerID {
                style.accentColor.setStroke()
                labelPath.lineWidth = 2
                labelPath.stroke()
            }
            let attributes: [NSAttributedString.Key: Any] = [
                .font: style.markerFont,
                .foregroundColor: color
            ]
            (text as NSString).draw(at: NSPoint(x: rect.minX + 4, y: rect.minY + 2), withAttributes: attributes)
            context.restoreGState()
        }
    }

    private func drawTicks(_ context: CGContext, side: RulerSide, display: DisplayContext, scale: CGFloat, style: RulerThemeStyle) {
        let horizontal = side == .top || side == .bottom
        let rect = bandRect(side)
        let length = horizontal ? bounds.width : bounds.height
        let ticks = RulerMath.ticks(lengthInPoints: length, unit: settings.unit,
                                    context: display, zeroInset: band)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: style.font,
            .foregroundColor: settings.theme == .brutalism ? NSColor.black : style.labelColor
        ]
        context.saveGState()
        context.clip(to: rect)
        if style.useRoundedBands {
            NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10).addClip()
        }
        context.setLineWidth(1 / scale)
        context.setStrokeColor(style.separatorColor.cgColor)
        let inner = side == .top ? rect.maxY : side == .bottom ? rect.minY : side == .left ? rect.maxX : rect.minX
        if horizontal {
            line(context, from: NSPoint(x: rect.minX, y: snap(inner, scale)), to: NSPoint(x: rect.maxX, y: snap(inner, scale)))
        } else {
            line(context, from: NSPoint(x: snap(inner, scale), y: rect.minY), to: NSPoint(x: snap(inner, scale), y: rect.maxY))
        }
        context.setLineWidth(style.tickLineWidth / scale)
        for tick in ticks {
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
