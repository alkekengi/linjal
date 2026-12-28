import AppKit
import LinjalCore

@MainActor
final class RulerPanel: NSPanel {
    private let canvas = RulerCanvasView()
    private let autosaveName: String?
    private var floatingFrame: NSRect
    private var pinnedDisplayID: UInt32?
    /// Set for panels that belong to one display and must never move to another.
    private let staysOnDisplay: Bool
    /// Where the pointer was when a key last moved the selection: keys keep working until it moves away.
    private var keyboardAnchor: NSPoint?
    private var appearanceObservation: NSKeyValueObservation?
    private var pinnedDisplayFrame: NSRect?
    private var lastMousePoint: NSPoint?
    private var hoverSide: RulerSide?
    weak var rulerManager: FloatingRulerManager?
    private static let moveThresholdSquared: CGFloat = 0.25
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    var settings: RulerSettings { canvas.settings }
    var selectedGuideID: UUID? { canvas.selectedGuideID }
    /// Ruler keys are taken from other apps only while the pointer is on a ruler or on the selected guide.
    var wantsKeyboard: Bool {
        guard isVisible, let selectedGuideID else { return false }
        return hoverSide != nil || keyboardAnchor != nil || canvas.hoveredGuide?.id == selectedGuideID
    }
    private var mode: RulerMode { canvas.mode }

    init(on display: NSScreen? = nil, autosaveName: String? = "Linjal", offset: CGFloat = 0,
         staysOnDisplay: Bool = false) {
        self.autosaveName = autosaveName
        self.staysOnDisplay = staysOnDisplay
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
        // Rulers are not windows to zoom in and out: they appear and disappear at once.
        animationBehavior = .none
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
        if staysOnDisplay { pinnedDisplayID = display.flatMap(Self.displayID) }
        if frame != floatingFrame { setFrame(floatingFrame, display: false) }
        if let autosaveName {
            setFrameAutosaveName(autosaveName)
            setFrameUsingName(autosaveName, force: true)
            clampToVisibleScreen()
            floatingFrame = frame
        }
        appearanceObservation = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.updateAppearance() }
        }
        NotificationCenter.default.addObserver(self, selector: #selector(screenParametersChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(windowGeometryChanged),
                                               name: NSWindow.didMoveNotification, object: self)
        NotificationCenter.default.addObserver(self, selector: #selector(updateDisplayDensity),
                                               name: NSWindow.didChangeScreenNotification, object: self)
        NotificationCenter.default.addObserver(self, selector: #selector(windowGeometryChanged),
                                               name: NSWindow.didResizeNotification, object: self)
    }

    var displayContext: DisplayContext { canvas.display }
    var name: String? {
        get { canvas.name }
        set { canvas.name = newValue }
    }

    /// A floating ruler lies over other windows, so it takes the opposite of the system's look to stand out.
    /// The Invisible theme has no background of its own: its ticks must keep contrasting with the windows.
    private func updateAppearance() {
        guard mode == .floating, settings.theme == .normal else {
            if appearance != nil { appearance = nil }
            return
        }
        let systemIsDark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let opposite: NSAppearance.Name = systemIsDark ? .aqua : .darkAqua
        if appearance?.name != opposite { appearance = NSAppearance(named: opposite) }
    }

    func setSelectionHandler(_ select: @escaping (UUID?) -> Void) {
        canvas.onSelectGuide = select
    }

    func setGuideHandlers(add: @escaping (UUID, GuideAxis, Double) -> Void,
                          move: @escaping (UUID, Double) -> Void, remove: @escaping (UUID) -> Void, color: @escaping (UUID, Int) -> Void,
                          toggleLock: @escaping () -> Void) {
        canvas.onColorGuide = color
        canvas.onToggleGuidesLocked = toggleLock
        canvas.onAddGuide = add
        canvas.onMoveGuide = move
        canvas.onRemoveGuide = remove
    }

    func holdKeyboard() {
        keyboardAnchor = NSEvent.mouseLocation
    }

    func maximumGuidePosition(axis: GuideAxis) -> Double { canvas.maximumGuidePosition(axis: axis) }

    func allowedGuidePosition(_ points: Double, axis: GuideAxis) -> Double { canvas.allowedGuidePosition(points, axis: axis) }

    func guidePosition(atScreen point: NSPoint, axis: GuideAxis) -> Double {
        canvas.guidePosition(at: canvas.convert(convertPoint(fromScreen: point), from: nil), axis: axis)
    }

    func selectGuide(_ id: UUID?) {
        guard canvas.selectedGuideID != id else { return }
        canvas.selectedGuideID = id
        rulerManager?.panelSelectionDidChange(self)
    }

    func setMeasurementHandler(add: @escaping (RulerSide, Double, Double) -> Void) {
        canvas.onAddMeasurement = add
    }

    func setMeasurementColorHandler(_ color: @escaping (UUID, Int) -> Void) {
        canvas.onColorMeasurement = color
    }

    func setMeasurementRemovalHandler(_ remove: @escaping (UUID) -> Void) {
        canvas.onRemoveMeasurement = remove
    }

    @objc private func updateDisplayDensity() {
        let pinned = pinnedDisplayID.flatMap { id in NSScreen.screens.first { Self.displayID($0) == id } }
        guard let display = pinned ?? connectedWindowDisplay, let id = Self.displayID(display) else { return }
        let size = CGDisplayScreenSize(id)
        canvas.pointsPerMillimeter = DisplayContext.pointsPerMillimeter(
            widthPoints: display.frame.width, heightPoints: display.frame.height,
            widthMillimeters: size.width, heightMillimeters: size.height)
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
        if let anchor = keyboardAnchor, hypot(screenPoint.x - anchor.x, screenPoint.y - anchor.y) > 12 {
            keyboardAnchor = nil
        }
        let mask: UInt8
        if mode == .floating || settings.alwaysVisible {
            mask = Self.mask(of: settings.sides)
        } else if pinnedDisplayFrame?.contains(screenPoint) == true {
            mask = Self.edgeMask(for: settings.sides, point: screenPoint, frame: frame)
        } else {
            mask = 0
        }
        applyRevealedMask(mask)
        guard frame.contains(screenPoint) else {
            ignoreMouse()
            return
        }

        let point = canvas.convert(convertPoint(fromScreen: screenPoint), from: nil)
        let hoveredSide = canvas.side(at: point)
        let ignore = hoveredSide == nil && !canvas.acceptsMouse(at: point)
        if ignoresMouseEvents != ignore { ignoresMouseEvents = ignore }
        canvas.hoverGuide(at: point)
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
        canvas.clearHoveredGuide()
        clearHover()
    }

    private func clearHover() {
        if canvas.hoverPoint != nil { canvas.hoverPoint = nil }
        hoverSide = nil
    }

    private func applyRevealedMask(_ mask: UInt8) {
        guard Self.mask(of: canvas.sides) != mask else { return }
        canvas.sides = Self.set(from: mask)
        // Only rulers that come and go with the pointer fade, and only if the system allows motion.
        if mode == .screenPinned, !settings.alwaysVisible, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            canvas.fadeToCurrentContent()
        }
        clearHover()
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
            keyboardAnchor = nil
            if selectedGuideID != nil { canvas.onSelectGuide?(nil) }
        }
        refreshMouseState(force: true)
        rulerManager?.panelVisibilityDidChange(self, visible: visible)
    }

    func sideUnderMouse() -> RulerSide? {
        guard isVisible else { return nil }
        let windowPoint = convertPoint(fromScreen: NSEvent.mouseLocation)
        return canvas.side(at: canvas.convert(windowPoint, from: nil))
    }

    func update(settings: RulerSettings) {
        guard canvas.settings != settings || mode != settings.mode else { return }
        canvas.settings = settings
        sharingType = settings.appearInCapture ? .readOnly : .none
        if mode != settings.mode { apply(mode: settings.mode) }
        updateDisplayDensity()
        updateAppearance()
        if let id = selectedGuideID {
            let guidesFixed = settings.guidesLocked || settings.guidesHidden
            if guidesFixed || !settings.guides.contains(where: { $0.id == id }) {
                canvas.onSelectGuide?(nil)
            }
        }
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
        updateDisplayDensity()
        windowGeometryChanged()
        rulerManager?.panelDisplayDidChange(self)
    }

    /// Identifies the pinned display across restarts and reconnections.
    var pinnedDisplayKey: String? {
        guard mode == .screenPinned, let pinnedDisplayID else { return nil }
        return Self.displayKey(pinnedDisplayID)
    }

    static func displayKey(_ display: NSScreen) -> String? {
        displayID(display).map(displayKey)
    }

    private static func displayKey(_ id: UInt32) -> String {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return "display-\(id)" }
        return CFUUIDCreateString(nil, uuid) as String
    }

    private func refreshPinnedFrame() {
        let pinned = pinnedDisplayID.flatMap { id in
            NSScreen.screens.first { Self.displayID($0) == id }
        }
        guard let display = pinned ?? (staysOnDisplay ? nil : connectedWindowDisplay ?? Self.defaultDisplay) else {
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
