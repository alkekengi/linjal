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
    /// Full Screen mode: one panel for each display the primary panel is not on.
    private var displayPanels: [String: RulerPanel] = [:]
    private var nextID = 1
    private var overlaysVisible = false
    private var mouseMonitors: [Any] = []
    private weak var selectedPanel: RulerPanel?
    private var keyboardContextActive = false
    var onKeyboardContextChanged: ((Bool) -> Void)?

    init(controller: RulerController) {
        self.controller = controller
        configure(primaryPanel)
        // Covers every menu of the app: the one in the menu bar and those opened with a right click.
        NotificationCenter.default.addObserver(self, selector: #selector(menuDidOpen),
                                               name: NSMenu.didBeginTrackingNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(menuDidClose),
                                               name: NSMenu.didEndTrackingNotification, object: nil)
    }

    var floatingRulers: [(id: Int, isShown: Bool)] {
        extraRulers.map { ($0.id, $0.isShown) }
    }

    @discardableResult
    func addFloatingRuler(on display: NSScreen? = nil) -> Int {
        controller.showIfHidden()
        let id = nextID
        nextID += 1
        let offset = CGFloat((id - 1) % 8 + 1) * 28
        let panel = RulerPanel(on: display, autosaveName: nil, offset: offset)
        panel.name = L("Ruler %@", String(id))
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
            syncDisplays()
            for other in panels where other !== primaryPanel {
                other.update(settings: projection(of: panel.settings, for: other))
            }
        }
        syncKeyboardContext()
    }

    func panelDisplayDidChange(_ panel: RulerPanel) {
        if panel === primaryPanel { syncDisplays() }
    }

    /// Matches the panels to the connected displays. Annotations of missing displays stay in the settings.
    private func syncDisplays() {
        var missing: [String: NSScreen] = [:]
        if let primaryKey = primaryPanel.pinnedDisplayKey {
            if controller.settings.activeDisplay != primaryKey {
                controller.dispatch(.activateDisplay(primaryKey))
            }
            for screen in NSScreen.screens {
                if let key = RulerPanel.displayKey(screen), key != primaryKey { missing[key] = screen }
            }
        }
        for (key, panel) in displayPanels where missing[key] == nil {
            displayPanels[key] = nil
            panel.setVisible(false)
            panel.close()
        }
        for (key, screen) in missing where displayPanels[key] == nil {
            let panel = RulerPanel(on: screen, autosaveName: nil, staysOnDisplay: true)
            displayPanels[key] = panel
            configure(panel)
            panel.update(settings: projection(of: controller.settings, for: panel))
            panel.setVisible(overlaysVisible)
        }
    }

    func panelVisibilityDidChange(_ panel: RulerPanel, visible: Bool) {
        if panel === primaryPanel {
            overlaysVisible = visible
            for ruler in extraRulers {
                ruler.panel.setVisible(visible && ruler.isShown)
            }
            for panel in displayPanels.values { panel.setVisible(visible) }
            if visible { startMonitoringMouse() } else { stopMonitoringMouse() }
        }
        syncKeyboardContext()
    }

    /// The pointer is not followed while a menu is open: it makes the menu stutter.
    @objc private func menuDidOpen() { stopMonitoringMouse() }

    @objc private func menuDidClose() {
        guard overlaysVisible else { return }
        startMonitoringMouse()
        refreshMouseState(force: true)
    }

    func panelSelectionDidChange(_ panel: RulerPanel) {
        if panel.selectedGuideID != nil {
            let previous = selectedPanel
            selectedPanel = panel
            if let previous, previous !== panel { selectGuide(nil, in: previous) }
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
        if controller.settings.mode == .floating, let display = RulerPanel.display(at: point) {
            primaryPanel.targetPinnedDisplay(display)
        }
        controller.dispatch(.attachSide(side))
    }

    /// Adds a guide under the pointer, or in the middle when asked from the menu.
    func addGuide(axis: GuideAxis, centered: Bool = false) {
        controller.showIfHidden()
        let point = NSEvent.mouseLocation
        let floating = extraRulers.reversed().map(\.panel).first { $0.isVisible && $0.frame.contains(point) }
        let display = RulerPanel.display(at: point).flatMap(RulerPanel.displayKey).flatMap { displayPanels[$0] }
        let panel = floating ?? display ?? primaryPanel
        let points = centered ? panel.allowedGuidePosition((panel.maximumGuidePosition(axis: axis) / 2).rounded(), axis: axis)
            : panel.guidePosition(atScreen: point, axis: axis)
        dispatch(.addGuide(id: UUID(), axis: axis, points: points), in: panel)
        if controller.settings.guidesHidden { controller.dispatch(.toggleGuidesHidden) }
    }

    /// Everything that can be cleared on its own: each display, then each floating ruler.
    var clearTargets: [(name: String, isEmpty: Bool, panel: RulerPanel)] {
        panels.map { panel in
            let display = NSScreen.screens.first { panel.pinnedDisplayKey != nil && RulerPanel.displayKey($0) == panel.pinnedDisplayKey }
            let annotations = panel.settings.annotations
            return (panel.name ?? display?.localizedName ?? L("Floating Panel"),
                    annotations.guides.isEmpty && annotations.measurements.isEmpty, panel)
        }
    }

    func clear(_ panel: RulerPanel) { dispatch(.clearAllAnnotations, in: panel) }

    /// Runs a clear command on every connected display and floating ruler.
    func clearEverywhere(_ command: RulerCommand) {
        for panel in panels { dispatch(command, in: panel) }
    }

    func selectNextGuide() {
        guard let panel = keyboardPanel else { return }
        guard !panel.settings.guidesLocked, !panel.settings.guidesHidden else { return }
        let ids = [GuideAxis.horizontal, .vertical].flatMap { axis in
            panel.settings.guides.filter { $0.axis == axis }.sorted { $0.points < $1.points }.map(\.id)
        }
        guard !ids.isEmpty else { return }
        let current = ids.firstIndex { $0 == panel.selectedGuideID } ?? -1
        panel.holdKeyboard()
        selectGuide(ids[(current + 1) % ids.count], in: panel)
    }

    func nudgeSelectedGuide(axis: GuideAxis, forward: Bool) {
        guard let panel = keyboardPanel, let id = panel.selectedGuideID,
              let guide = panel.settings.guides.first(where: { $0.id == id }) else { return }
        // A horizontal guide moves vertically, and the other way round.
        guard guide.axis != axis else { return }
        let unit = panel.settings.unit
        let step = RulerMath.precisionStep(for: unit) * unit.pointsPerUnit(panel.displayContext)
        let points = guide.points + (forward ? step : -step)
        panel.holdKeyboard()
        dispatch(.moveGuide(id: id, points: panel.allowedGuidePosition(points, axis: guide.axis)), in: panel)
    }

    func deleteSelectedGuide() {
        guard let panel = keyboardPanel, let id = panel.selectedGuideID else { return }
        dispatch(.removeGuide(id: id), in: panel)
    }

    func clearSelection() {
        guard let selectedPanel else { return }
        selectGuide(nil, in: selectedPanel)
    }

    private func configure(_ panel: RulerPanel) {
        panel.rulerManager = self
        panel.setSelectionHandler { [weak self, weak panel] id in
            guard let panel else { return }
            self?.selectGuide(id, in: panel)
        }
        panel.setGuideHandlers(
            add: { [weak self, weak panel] id, axis, points in
                guard let self, let panel else { return }
                self.dispatch(.addGuide(id: id, axis: axis, points: points), in: panel)
                if self.controller.settings.guidesHidden { self.controller.dispatch(.toggleGuidesHidden) }
            },
            move: { [weak self, weak panel] id, points in
                guard let panel else { return }
                self?.dispatch(.moveGuide(id: id, points: points), in: panel)
            },
            remove: { [weak self, weak panel] id in
                guard let panel else { return }
                self?.dispatch(.removeGuide(id: id), in: panel)
            },
            color: { [weak self, weak panel] id, color in
                guard let panel else { return }
                self?.dispatch(.setGuideColor(id: id, color: color), in: panel)
            },
            toggleLock: { [weak self] in self?.controller.dispatch(.toggleGuidesLocked) }
        )
        panel.setMeasurementHandler { [weak self, weak panel] side, start, end in
            guard let panel else { return }
            self?.dispatch(.addMeasurement(side: side, startPoints: start, endPoints: end), in: panel)
        }
        panel.setMeasurementColorHandler { [weak self, weak panel] id, color in
            guard let panel else { return }
            self?.dispatch(.setMeasurementColor(id: id, color: color), in: panel)
        }
        panel.setMeasurementRemovalHandler { [weak self, weak panel] id in
            guard let panel else { return }
            self?.dispatch(.removeMeasurement(id: id), in: panel)
        }
    }

    private func projection(of preferences: RulerSettings, for panel: RulerPanel) -> RulerSettings {
        var projected = preferences
        projected.otherDisplays = [:]
        if let key = displayKey(of: panel) {
            projected.activeDisplay = key
            projected.annotations = preferences.otherDisplays[key] ?? RulerAnnotations()
        } else {
            projected.mode = .floating
            projected.activeDisplay = nil
            projected.annotations = panel.settings.annotations
        }
        return projected
    }

    private func displayKey(of panel: RulerPanel) -> String? {
        displayPanels.first { $0.value === panel }?.key
    }

    private func selectGuide(_ id: UUID?, in panel: RulerPanel) {
        if panel === primaryPanel {
            controller.selectGuide(id)
        } else {
            panel.selectGuide(id)
        }
    }

    private func dispatch(_ command: RulerCommand, in panel: RulerPanel) {
        if panel === primaryPanel {
            controller.dispatch(command)
        } else if let key = displayKey(of: panel) {
            controller.dispatch(command, display: key)
        } else {
            panel.update(settings: RulerReducer.apply(command, to: panel.settings))
        }
    }

    private var panels: [RulerPanel] {
        [primaryPanel] + displayPanels.values + extraRulers.map(\.panel)
    }

    private var keyboardPanel: RulerPanel? {
        guard let selectedPanel, selectedPanel.wantsKeyboard else { return nil }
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
