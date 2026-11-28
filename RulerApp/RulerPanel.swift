import AppKit
import RulerCore

@MainActor
final class RulerPanel: NSPanel {
    private let canvas = RulerCanvasView()
    private let autosaveName: String?
    private var floatingFrame: NSRect
    private var pinnedDisplayID: UInt32?
    private var pinnedDisplayFrame: NSRect?
    private var lastMousePoint: NSPoint?
    private var hoverSide: RulerSide?
    weak var rulerManager: FloatingRulerManager?
    private static let moveThresholdSquared: CGFloat = 0.25
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    var settings: RulerSettings { canvas.settings }
    var selectedMarkerID: UUID? { canvas.selectedMarkerID }
    var isHoveringBand: Bool { hoverSide != nil }
    private var mode: RulerMode { canvas.mode }

    init(on display: NSScreen? = nil, autosaveName: String? = "RulerOverlay", offset: CGFloat = 0) {
        self.autosaveName = autosaveName
        let visible = (display ?? Self.defaultDisplay)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let size = NSSize(width: min(900, max(1, visible.width - 40)),
                          height: min(620, max(1, visible.height - 40)))
        let origin = NSPoint(x: min(visible.minX + 20 + offset, visible.maxX - size.width),
                             y: max(visible.minY, visible.maxY - size.height - 20 - offset))
        floatingFrame = NSRect(origin: origin, size: size)
        super.init(contentRect: floatingFrame,
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        sharingType = .none
        hasShadow = true
        isReleasedWhenClosed = false
        isMovableByWindowBackground = false
        ignoresMouseEvents = true
        minSize = NSSize(width: 320, height: 260)
        contentView = canvas
        canvas.mode = .floating
        if frame != floatingFrame { setFrame(floatingFrame, display: false) }
        if let autosaveName {
            setFrameAutosaveName(autosaveName)
            setFrameUsingName(autosaveName, force: true)
            clampToVisibleScreen()
            floatingFrame = frame
        }
        NotificationCenter.default.addObserver(self, selector: #selector(screenParametersChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(windowGeometryChanged),
                                               name: NSWindow.didMoveNotification, object: self)
        NotificationCenter.default.addObserver(self, selector: #selector(windowGeometryChanged),
                                               name: NSWindow.didResizeNotification, object: self)
    }

    func setMarkerHandlers(add: @escaping (RulerSide, Double) -> UUID?,
                           select: @escaping (UUID?) -> Void, move: @escaping (UUID, Double) -> Void) {
        canvas.onAddMarker = add
        canvas.onSelectMarker = select
        canvas.onMoveMarker = move
    }

    func selectMarker(_ id: UUID?) {
        guard canvas.selectedMarkerID != id else { return }
        canvas.selectedMarkerID = id
        rulerManager?.panelSelectionDidChange(self)
    }

    func setMeasurementHandler(add: @escaping (RulerSide, Double, Double) -> Void) {
        canvas.onAddMeasurement = add
    }

    func setMeasurementRemovalHandler(_ remove: @escaping (UUID) -> Void) {
        canvas.onRemoveMeasurement = remove
    }

    @objc private func windowGeometryChanged() {
        refreshMouseState(force: true)
        rulerManager?.syncKeyboardContext()
    }

    func refreshMouseState(at screenPoint: NSPoint = NSEvent.mouseLocation, force: Bool = false) {
        guard isVisible else {
            ignoreMouse()
            return
        }
        guard NSEvent.pressedMouseButtons == 0 else { return }
        if !force, let previous = lastMousePoint {
            let dx = screenPoint.x - previous.x
            let dy = screenPoint.y - previous.y
            if dx * dx + dy * dy <= Self.moveThresholdSquared { return }
        }
        lastMousePoint = screenPoint
        let mask: UInt8
        if mode == .floating || settings.alwaysVisible {
            mask = Self.mask(of: settings.sides)
        } else if pinnedDisplayFrame?.contains(screenPoint) == true {
            mask = Self.edgeMask(for: settings.sides, point: screenPoint, frame: frame)
        } else {
            mask = 0
        }
        applyRevealedMask(mask)
        guard frame.contains(screenPoint), mode == .floating || mask != 0 else {
            ignoreMouse()
            return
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
        } else {
            clearHover()
        }
    }

    private func ignoreMouse() {
        if !ignoresMouseEvents { ignoresMouseEvents = true }
        clearHover()
    }

    private func clearHover() {
        if canvas.hoverPoint != nil { canvas.hoverPoint = nil }
        hoverSide = nil
    }

    private func applyRevealedMask(_ mask: UInt8) {
        guard Self.mask(of: canvas.sides) != mask else { return }
        canvas.sides = Self.set(from: mask)
        clearHover()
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
        } else {
            orderOut(nil)
            if selectedMarkerID != nil { canvas.onSelectMarker?(nil) }
        }
        refreshMouseState(force: true)
        rulerManager?.panelVisibilityDidChange(self, visible: visible)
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
        guard canvas.settings != settings || mode != settings.mode else { return }
        canvas.settings = settings
        sharingType = settings.appearInCapture ? .readOnly : .none
        if mode != settings.mode { apply(mode: settings.mode) }
        refreshMouseState(force: true)
        rulerManager?.panelSettingsDidChange(self)
    }

    private func apply(mode newMode: RulerMode) {
        canvas.mode = newMode
        if newMode == .screenPinned {
            floatingFrame = frame
            if let autosaveName {
                saveFrame(usingName: autosaveName)
                setFrameAutosaveName("")
            }
            hasShadow = false
            refreshPinnedFrame()
        } else {
            pinnedDisplayID = nil
            pinnedDisplayFrame = nil
            setFrame(floatingFrame, display: true)
            clampToVisibleScreen()
            floatingFrame = frame
            if let autosaveName { setFrameAutosaveName(autosaveName) }
            hasShadow = true
        }
    }

    func targetPinnedDisplay(_ display: NSScreen) {
        pinnedDisplayID = Self.displayID(display)
        if mode == .screenPinned {
            refreshPinnedFrame()
            windowGeometryChanged()
        }
    }

    @objc private func screenParametersChanged() {
        if mode == .screenPinned {
            refreshPinnedFrame()
        } else {
            clampToVisibleScreen()
        }
        windowGeometryChanged()
    }

    private func refreshPinnedFrame() {
        let pinned = pinnedDisplayID.flatMap { id in
            NSScreen.screens.first { Self.displayID($0) == id }
        }
        guard let display = pinned ?? connectedWindowDisplay ?? Self.defaultDisplay else {
            pinnedDisplayFrame = nil
            return
        }
        pinnedDisplayID = Self.displayID(display)
        pinnedDisplayFrame = display.frame
        let visible = display.visibleFrame
        if frame != visible { setFrame(visible, display: true) }
        canvas.needsDisplay = true
    }

    private func clampToVisibleScreen() {
        guard let visible = (connectedWindowDisplay ?? Self.defaultDisplay)?.visibleFrame else { return }
        var adjusted = frame
        adjusted.size.width = min(adjusted.width, visible.width)
        adjusted.size.height = min(adjusted.height, visible.height)
        adjusted.origin.x = min(max(adjusted.minX, visible.minX), visible.maxX - adjusted.width)
        adjusted.origin.y = min(max(adjusted.minY, visible.minY), visible.maxY - adjusted.height)
        if frame != adjusted { setFrame(adjusted, display: false) }
    }

    private var connectedWindowDisplay: NSScreen? {
        guard let screen, let id = Self.displayID(screen) else { return nil }
        return NSScreen.screens.first { Self.displayID($0) == id }
    }

    static func display(at point: NSPoint) -> NSScreen? {
        NSScreen.screens.first { $0.frame.contains(point) }
    }

    private static var defaultDisplay: NSScreen? {
        display(at: NSEvent.mouseLocation) ?? NSScreen.screens.first
    }

    private static func displayID(_ display: NSScreen) -> UInt32? {
        (display.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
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
