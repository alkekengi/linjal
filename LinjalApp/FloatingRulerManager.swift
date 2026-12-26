import AppKit
import LinjalCore

@MainActor
final class FloatingRulerManager {
    private struct FloatingRuler {
        let id: Int
        let panel: RulerPanel
        var isShown = true
    }

    let primaryPanel = RulerPanel()
    private let controller: RulerController
    private var extraRulers: [FloatingRuler] = []
    private var nextID = 1
    private var overlaysVisible = false
    private var mouseMonitors: [Any] = []
    private weak var selectedPanel: RulerPanel?
    private var keyboardContextActive = false
    var onKeyboardContextChanged: ((Bool) -> Void)?

    init(controller: RulerController) {
        self.controller = controller
        configure(primaryPanel)
    }

    var floatingRulers: [(id: Int, isShown: Bool)] {
        extraRulers.map { ($0.id, $0.isShown) }
    }

    @discardableResult
    func addFloatingRuler(on display: NSScreen? = nil) -> Int {
        let id = nextID
        nextID += 1
        let offset = CGFloat((id - 1) % 8 + 1) * 28
        let panel = RulerPanel(on: display, autosaveName: nil, offset: offset)
        configure(panel)
        extraRulers.append(FloatingRuler(id: id, panel: panel))
        panel.update(settings: projection(of: controller.settings, for: panel))
        panel.setVisible(overlaysVisible)
        return id
    }

    func setFloatingRulerVisible(_ visible: Bool, id: Int) {
        guard let index = extraRulers.firstIndex(where: { $0.id == id }) else { return }
        extraRulers[index].isShown = visible
        extraRulers[index].panel.setVisible(overlaysVisible && visible)
    }

    func removeFloatingRuler(id: Int) {
        guard let index = extraRulers.firstIndex(where: { $0.id == id }) else { return }
        let panel = extraRulers.remove(at: index).panel
        panel.setVisible(false)
        panel.close()
    }

    func panelSettingsDidChange(_ panel: RulerPanel) {
        if panel === primaryPanel {
            for ruler in extraRulers {
                ruler.panel.update(settings: projection(of: panel.settings, for: ruler.panel))
            }
        }
        syncKeyboardContext()
    }

    func panelVisibilityDidChange(_ panel: RulerPanel, visible: Bool) {
        if panel === primaryPanel {
            overlaysVisible = visible
            for ruler in extraRulers {
                ruler.panel.setVisible(visible && ruler.isShown)
            }
            if visible { startMonitoringMouse() } else { stopMonitoringMouse() }
        }
        syncKeyboardContext()
    }

    func panelSelectionDidChange(_ panel: RulerPanel) {
        if panel.selectedMarkerID != nil {
            let previous = selectedPanel
            selectedPanel = panel
            if let previous, previous !== panel { selectMarker(nil, in: previous) }
        } else if selectedPanel === panel {
            selectedPanel = nil
        }
        syncKeyboardContext()
    }

    func syncKeyboardContext() {
        let active = keyboardPanel != nil
        guard active != keyboardContextActive else { return }
        keyboardContextActive = active
        onKeyboardContextChanged?(active)
    }

    func attachSideUnderCursor() {
        let point = NSEvent.mouseLocation
        guard let panel = panelReceivingMouse(at: point), let side = panel.sideUnderMouse() else { return }
        if let display = RulerPanel.display(at: point) {
            primaryPanel.targetPinnedDisplay(display)
        }
        controller.dispatch(.attachSide(side))
    }

    func addRule(axis: RuleAxis) {
        let panel = keyboardPanel ?? primaryPanel
        guard let (side, points) = panel.rulePlacement(axis: axis) else { return }
        selectMarker(addMarker(side: side, points: points, in: panel), in: panel)
    }

    func selectNextMarker() {
        guard let panel = keyboardPanel else { return }
        let ordered = panel.settings.markers.sorted { first, second in
            if first.side != second.side { return first.side.rawValue < second.side.rawValue }
            return first.points < second.points
        }
        guard !ordered.isEmpty else { return }
        let current = ordered.firstIndex { $0.id == panel.selectedMarkerID } ?? -1
        selectMarker(ordered[(current + 1) % ordered.count].id, in: panel)
    }

    func nudgeSelectedMarker(axis: RuleAxis, forward: Bool) {
        guard let panel = keyboardPanel, let id = panel.selectedMarkerID,
              let marker = panel.settings.markers.first(where: { $0.id == id }) else { return }
        let horizontal = marker.side == .top || marker.side == .bottom
        guard (axis == .horizontal) == horizontal else { return }
        let unit = panel.settings.unit
        let display = DisplayContext(pixelsPerPoint: Double(panel.backingScaleFactor))
        let step = RulerMath.precisionStep(for: unit) * unit.pointsPerUnit(display)
        dispatch(.moveMarker(id: id, pointsDelta: forward ? step : -step), in: panel)
    }

    func deleteSelectedMarker() {
        guard let panel = keyboardPanel, let id = panel.selectedMarkerID else { return }
        dispatch(.removeMarker(id: id), in: panel)
    }

    func clearMarkerSelection() {
        guard let selectedPanel else { return }
        selectMarker(nil, in: selectedPanel)
    }

    private func configure(_ panel: RulerPanel) {
        panel.rulerManager = self
        panel.setMarkerHandlers(
            add: { [weak self, weak panel] side, points in
                guard let panel else { return nil }
                return self?.addMarker(side: side, points: points, in: panel)
            },
            select: { [weak self, weak panel] id in
                guard let panel else { return }
                self?.selectMarker(id, in: panel)
            },
            move: { [weak self, weak panel] id, delta in
                guard let panel else { return }
                self?.dispatch(.moveMarker(id: id, pointsDelta: delta), in: panel)
            }
        )
        panel.setMeasurementHandler { [weak self, weak panel] side, start, end in
            guard let panel else { return }
            self?.dispatch(.addMeasurement(side: side, startPoints: start, endPoints: end), in: panel)
        }
        panel.setMeasurementRemovalHandler { [weak self, weak panel] id in
            guard let panel else { return }
            self?.dispatch(.removeMeasurement(id: id), in: panel)
        }
    }

    private func projection(of preferences: RulerSettings, for panel: RulerPanel) -> RulerSettings {
        var projected = preferences
        projected.mode = .floating
        projected.markers = panel.settings.markers
        projected.measurements = panel.settings.measurements
        return projected
    }

    private func addMarker(side: RulerSide, points: Double, in panel: RulerPanel) -> UUID? {
        if panel === primaryPanel { return controller.addMarker(side: side, points: points) }
        let count = panel.settings.markers.count
        dispatch(.addMarker(side: side, points: points), in: panel)
        return panel.settings.markers.count > count ? panel.settings.markers.last?.id : nil
    }

    private func selectMarker(_ id: UUID?, in panel: RulerPanel) {
        if panel === primaryPanel {
            controller.selectMarker(id)
        } else {
            panel.selectMarker(id)
        }
    }

    private func dispatch(_ command: RulerCommand, in panel: RulerPanel) {
        if panel === primaryPanel {
            controller.dispatch(command)
        } else {
            let settings = RulerReducer.apply(command, to: panel.settings)
            if let id = panel.selectedMarkerID, !settings.markers.contains(where: { $0.id == id }) {
                panel.selectMarker(nil)
            }
            panel.update(settings: settings)
        }
    }

    private var panels: [RulerPanel] {
        [primaryPanel] + extraRulers.map(\.panel)
    }

    private var keyboardPanel: RulerPanel? {
        if let panel = panelReceivingMouse(at: NSEvent.mouseLocation), panel.isHoveringBand { return panel }
        guard let selectedPanel, selectedPanel.isVisible else { return nil }
        return selectedPanel
    }

    private func panelReceivingMouse(at point: NSPoint) -> RulerPanel? {
        let candidates = panels.filter { $0.isVisible && !$0.ignoresMouseEvents && $0.frame.contains(point) }
        guard candidates.count > 1 else { return candidates.first }
        let windowNumber = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0)
        return candidates.first { $0.windowNumber == windowNumber }
    }

    private func startMonitoringMouse() {
        guard mouseMonitors.isEmpty else { return }
        let types: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseUp, .rightMouseUp, .otherMouseUp]
        let global = NSEvent.addGlobalMonitorForEvents(matching: types) { [weak self] event in
            MainActor.assumeIsolated { self?.refreshMouseState(force: event.type != .mouseMoved) }
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: types) { [weak self] event in
            MainActor.assumeIsolated { self?.refreshMouseState(force: event.type != .mouseMoved) }
            return event
        }
        mouseMonitors = [global, local].compactMap { $0 }
    }

    private func stopMonitoringMouse() {
        for monitor in mouseMonitors { NSEvent.removeMonitor(monitor) }
        mouseMonitors.removeAll()
    }

    private func refreshMouseState(force: Bool) {
        let point = NSEvent.mouseLocation
        for panel in panels where panel.isVisible {
            panel.refreshMouseState(at: point, force: force)
        }
        syncKeyboardContext()
    }
}
