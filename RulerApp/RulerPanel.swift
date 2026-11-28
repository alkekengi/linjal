import AppKit
import RulerCore

@MainActor
final class RulerPanel: NSPanel {
    private let canvas = RulerCanvasView()
    private var floatingFrame: NSRect
    private var mode: RulerMode = .floating
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var lastMousePoint: NSPoint?
    private var hoverSide: RulerSide?
    private var keyboardContextActive = false
    var onKeyboardContextChanged: ((Bool) -> Void)?
    private static let moveThresholdSquared: CGFloat = 0.25
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init() {
        let visible = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let size = NSSize(width: min(900, visible.width - 40), height: min(620, visible.height - 40))
        let origin = NSPoint(x: visible.minX + 20, y: visible.maxY - size.height - 20)
        floatingFrame = NSRect(origin: origin, size: size)
        super.init(contentRect: floatingFrame,
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        sharingType = .none
        hasShadow = true
        isMovableByWindowBackground = false
        ignoresMouseEvents = true
        minSize = NSSize(width: 320, height: 260)
        contentView = canvas
        setFrameAutosaveName("RulerOverlay")
        setFrameUsingName("RulerOverlay")
        clampToVisibleScreen()
        floatingFrame = frame
        NotificationCenter.default.addObserver(self, selector: #selector(screenParametersChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(windowGeometryChanged),
                                               name: NSWindow.didMoveNotification, object: self)
        NotificationCenter.default.addObserver(self, selector: #selector(windowGeometryChanged),
                                               name: NSWindow.didResizeNotification, object: self)
        installMouseMonitors()
    }

    func setMarkerHandlers(add: @escaping (RulerSide, Double) -> UUID?,
                           select: @escaping (UUID?) -> Void, move: @escaping (UUID, Double) -> Void) {
        canvas.onAddMarker = add
        canvas.onSelectMarker = select
        canvas.onMoveMarker = move
    }

    func selectMarker(_ id: UUID?) { canvas.selectedMarkerID = id }

    func setMeasurementHandler(add: @escaping (RulerSide, Double, Double) -> Void) {
        canvas.onAddMeasurement = add
    }

    func setMeasurementRemovalHandler(_ remove: @escaping (UUID) -> Void) {
        canvas.onRemoveMeasurement = remove
    }

    private func installMouseMonitors() {
        let types: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseUp, .rightMouseUp, .otherMouseUp]
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: types) { [weak self] event in
            MainActor.assumeIsolated { self?.updateMouseState(force: event.type != .mouseMoved) }
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: types) { [weak self] event in
            MainActor.assumeIsolated { self?.updateMouseState(force: event.type != .mouseMoved) }
            return event
        }
    }

    private func removeMouseMonitors() {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
            self.localMouseMonitor = nil
        }
    }

    @objc private func windowGeometryChanged() {
        updateMouseState(force: true)
    }

    private func syncKeyboardContext() {
        let active = isVisible && (hoverSide != nil || canvas.selectedMarkerID != nil)
        guard active != keyboardContextActive else { return }
        keyboardContextActive = active
        onKeyboardContextChanged?(active)
    }

    private func updateMouseState(force: Bool = false) {
        defer { syncKeyboardContext() }
        guard isVisible else {
            if !ignoresMouseEvents { ignoresMouseEvents = true }
            if canvas.hoverPoint != nil {
                canvas.hoverPoint = nil
                hoverSide = nil
            }
            return
        }
        let screenPoint = NSEvent.mouseLocation
        guard NSEvent.pressedMouseButtons == 0 else { return }
        if !force, let previous = lastMousePoint {
            let dx = screenPoint.x - previous.x
            let dy = screenPoint.y - previous.y
            if dx * dx + dy * dy <= Self.moveThresholdSquared { return }
        }
        lastMousePoint = screenPoint
        if mode == .floating {
            applyRevealedMask(Self.mask(of: canvas.settings.sides))
            if !frame.contains(screenPoint) {
                if canvas.hoverPoint != nil {
                    canvas.hoverPoint = nil
                    hoverSide = nil
                }
                if !ignoresMouseEvents { ignoresMouseEvents = true }
                return
            }
        } else {
            let mask = canvas.settings.alwaysVisible
                ? Self.mask(of: canvas.settings.sides)
                : Self.edgeMask(for: canvas.settings.sides, point: screenPoint, frame: frame)
            applyRevealedMask(mask)
            if mask == 0 {
                if !ignoresMouseEvents { ignoresMouseEvents = true }
                if canvas.hoverPoint != nil {
                    canvas.hoverPoint = nil
                    hoverSide = nil
                }
                return
            }
        }
        let point = canvas.convert(convertPoint(fromScreen: screenPoint), from: nil)
        let hoveredSide = canvas.side(at: point)
        let ignore = hoveredSide == nil && !canvas.acceptsMouse(at: point)
        if ignoresMouseEvents != ignore { ignoresMouseEvents = ignore }
        if let hoveredSide {
            if hoverSide == hoveredSide, let previous = canvas.hoverPoint {
                let dx = point.x - previous.x
                let dy = point.y - previous.y
                if dx * dx + dy * dy <= Self.moveThresholdSquared { return }
            }
            canvas.hoverPoint = point
            hoverSide = hoveredSide
        } else if canvas.hoverPoint != nil {
            canvas.hoverPoint = nil
            hoverSide = nil
        }
    }

    private func applyRevealedMask(_ mask: UInt8) {
        guard Self.mask(of: canvas.sides) != mask else { return }
        canvas.sides = Self.set(from: mask)
        canvas.hoverPoint = nil
        hoverSide = nil
        if let id = canvas.selectedMarkerID,
           let marker = canvas.settings.markers.first(where: { $0.id == id }),
           mask & marker.side.mask == 0 {
            canvas.onSelectMarker?(nil)
        }
    }

    private static func mask(of sides: Set<RulerSide>) -> UInt8 {
        var mask: UInt8 = 0
        for side in sides { mask |= side.mask }
        return mask
    }

    private static func set(from mask: UInt8) -> Set<RulerSide> {
        var sides: Set<RulerSide> = []
        for side in RulerSide.allCases where mask & side.mask != 0 {
            sides.insert(side)
        }
        return sides
    }

    private static func edgeMask(for sides: Set<RulerSide>, point: NSPoint, frame: NSRect) -> UInt8 {
        var mask: UInt8 = 0
        for side in sides {
            let near: Bool
            switch side {
            case .top: near = abs(point.y - frame.maxY) <= 60 && (frame.minX...frame.maxX).contains(point.x)
            case .bottom: near = abs(point.y - frame.minY) <= 60 && (frame.minX...frame.maxX).contains(point.x)
            case .left: near = abs(point.x - frame.minX) <= 60 && (frame.minY...frame.maxY).contains(point.y)
            case .right: near = abs(point.x - frame.maxX) <= 60 && (frame.minY...frame.maxY).contains(point.y)
            }
            if near { mask |= side.mask }
        }
        return mask
    }

    func setVisible(_ visible: Bool) {
        if visible {
            orderFrontRegardless()
            if globalMouseMonitor == nil { installMouseMonitors() }
        } else {
            orderOut(nil)
            removeMouseMonitors()
        }
        updateMouseState(force: true)
    }

    func sideUnderMouse() -> RulerSide? {
        guard isVisible else { return nil }
        let windowPoint = convertPoint(fromScreen: NSEvent.mouseLocation)
        return canvas.side(at: canvas.convert(windowPoint, from: nil))
    }

    func rulePlacement(axis: RuleAxis) -> (RulerSide, Double)? {
        let point = canvas.convert(convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
        let fallback: RulerSide = axis == .horizontal ? .top : .left
        let side = (isVisible ? canvas.side(at: point, axis: axis) : nil) ?? fallback
        return (side, canvas.markerPosition(at: point, side: side))
    }

    func update(settings: RulerSettings) {
        canvas.settings = settings
        sharingType = settings.appearInCapture ? .readOnly : .none
        if mode != settings.mode { apply(mode: settings.mode) }
        canvas.mode = mode
        updateMouseState(force: true)
    }

    func apply(mode newMode: RulerMode) {
        guard mode != newMode else { return }
        if newMode == .screenPinned {
            floatingFrame = frame
            saveFrame(usingName: "RulerOverlay")
            setFrameAutosaveName("")
            mode = newMode
            hasShadow = false
            refreshPinnedFrame()
        } else {
            mode = newMode
            setFrame(floatingFrame, display: true)
            clampToVisibleScreen()
            floatingFrame = frame
            setFrameAutosaveName("RulerOverlay")
            hasShadow = true
        }
        canvas.mode = mode
    }

    @objc private func screenParametersChanged() {
        if mode == .screenPinned {
            refreshPinnedFrame()
            updateMouseState(force: true)
        }
    }

    private func refreshPinnedFrame() {
        guard let visible = NSScreen.main?.visibleFrame else { return }
        setFrame(visible, display: true)
        canvas.needsDisplay = true
    }

    private func clampToVisibleScreen() {
        guard let visible = NSScreen.main?.visibleFrame else { return }
        var adjusted = frame
        adjusted.size.width = min(adjusted.width, visible.width)
        adjusted.size.height = min(adjusted.height, visible.height)
        adjusted.origin.x = min(max(adjusted.minX, visible.minX), visible.maxX - adjusted.width)
        adjusted.origin.y = min(max(adjusted.minY, visible.minY), visible.maxY - adjusted.height)
        setFrame(adjusted, display: false)
    }
}

private extension RulerSide {
    var mask: UInt8 {
        switch self {
        case .top: 1
        case .bottom: 2
        case .left: 4
        case .right: 8
        }
    }
}
