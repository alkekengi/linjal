import AppKit
import LinjalCore

enum RuleAxis {
    case horizontal, vertical
}

@MainActor
final class RulerController {
    private let store: SettingsStore
    private(set) var settings: RulerSettings
    private weak var panel: RulerPanel?
    private weak var menu: StatusMenuController?
    private var isVisible = true
    private var selectedMarkerID: UUID?
    var onSelectionChanged: ((Bool) -> Void)?

    init(store: SettingsStore) {
        self.store = store
        settings = store.load()
    }

    func connect(panel: RulerPanel, menu: StatusMenuController) {
        self.panel = panel
        self.menu = menu
        updateViews()
    }

    func dispatch(_ command: RulerCommand) {
        settings = RulerReducer.apply(command, to: settings)
        if let id = selectedMarkerID, !settings.markers.contains(where: { $0.id == id }) {
            selectMarker(nil)
        }
        store.save(settings)
        updateViews()
    }

    func toggleVisibility() {
        isVisible.toggle()
        if !isVisible { selectMarker(nil) }
        panel?.setVisible(isVisible)
    }

    func addMarker(side: RulerSide, points: Double) -> UUID? {
        let count = settings.markers.count
        dispatch(.addMarker(side: side, points: points))
        return settings.markers.count > count ? settings.markers.last?.id : nil
    }

    func addRule(axis: RuleAxis) {
        guard let (side, points) = panel?.rulePlacement(axis: axis) else { return }
        selectMarker(addMarker(side: side, points: points))
    }

    func addMeasurement(side: RulerSide, startPoints: Double, endPoints: Double) {
        dispatch(.addMeasurement(side: side, startPoints: startPoints, endPoints: endPoints))
    }

    func removeMeasurement(id: UUID) {
        dispatch(.removeMeasurement(id: id))
    }

    func clearLines(axis: RuleAxis) {
        let sides: Set<RulerSide> = switch axis {
        case .horizontal: [.top, .bottom]
        case .vertical: [.left, .right]
        }
        dispatch(.clearLines(sides: sides))
    }

    func clearOverlays() {
        dispatch(.clearMeasurements)
    }

    func clearAllAnnotations() {
        dispatch(.clearAllAnnotations)
    }

    func selectMarker(_ id: UUID?) {
        guard selectedMarkerID != id else { return }
        selectedMarkerID = id
        panel?.selectMarker(id)
        onSelectionChanged?(id != nil)
    }

    func deleteSelectedMarker() {
        guard let id = selectedMarkerID else { return }
        selectMarker(nil)
        dispatch(.removeMarker(id: id))
    }

    func selectNextMarker() {
        let ordered = settings.markers.sorted { first, second in
            if first.side.rawValue != second.side.rawValue { return first.side.rawValue < second.side.rawValue }
            return first.points < second.points
        }
        guard !ordered.isEmpty else { return }
        let current = ordered.firstIndex { $0.id == selectedMarkerID } ?? -1
        selectMarker(ordered[(current + 1) % ordered.count].id)
    }

    func nudgeSelectedMarker(axis: RuleAxis, forward: Bool) {
        guard let id = selectedMarkerID,
              let marker = settings.markers.first(where: { $0.id == id }) else { return }
        let horizontal = marker.side == .top || marker.side == .bottom
        guard (axis == .horizontal) == horizontal else { return }
        let display = DisplayContext(pixelsPerPoint: Double(NSScreen.main?.backingScaleFactor ?? 2))
        let step = RulerMath.precisionStep(for: settings.unit) * settings.unit.pointsPerUnit(display)
        dispatch(.moveMarker(id: id, pointsDelta: forward ? step : -step))
    }

    func clearMarkerSelection() {
        selectMarker(nil)
    }

    func attachSideUnderCursor() {
        guard let side = panel?.sideUnderMouse() else { return }
        dispatch(.attachSide(side))
    }

    private func updateViews() {
        panel?.update(settings: settings)
        menu?.update(settings: settings)
    }
}
