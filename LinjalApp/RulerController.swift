import AppKit
import LinjalCore

@MainActor
final class RulerController {
    private let store: SettingsStore
    private(set) var settings: RulerSettings
    private weak var panel: RulerPanel?
    private weak var menu: StatusMenuController?
    private(set) var isVisible = true
    private var selectedGuideID: UUID?
    var onVisibilityChanged: ((Bool) -> Void)?
    var onSettingsChanged: ((RulerSettings) -> Void)?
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
        if let id = selectedGuideID, !settings.guides.contains(where: { $0.id == id }) {
            selectGuide(nil)
        }
        store.save(settings)
        updateViews()
    }

    /// Applies an annotation command to a display other than the primary panel's.
    func dispatch(_ command: RulerCommand, display: String) {
        settings = RulerReducer.apply(command, to: settings, display: display)
        store.save(settings)
        updateViews()
    }

    func toggleVisibility() {
        isVisible.toggle()
        if !isVisible { selectGuide(nil) }
        panel?.setVisible(isVisible)
        menu?.update(isVisible: isVisible)
        onVisibilityChanged?(isVisible)
    }

    /// Adding something, or opening the app again, must never leave the user looking at nothing.
    func showIfHidden() {
        if !isVisible { toggleVisibility() }
    }

    func hideIfShown() {
        if isVisible { toggleVisibility() }
    }

    func selectGuide(_ id: UUID?) {
        guard selectedGuideID != id else { return }
        selectedGuideID = id
        panel?.selectGuide(id)
        onSelectionChanged?(id != nil)
    }

    func attachSideUnderCursor() {
        guard let side = panel?.sideUnderMouse() else { return }
        dispatch(.attachSide(side))
    }

    private func updateViews() {
        panel?.update(settings: settings)
        menu?.update(settings: settings)
        onSettingsChanged?(settings)
    }
}
