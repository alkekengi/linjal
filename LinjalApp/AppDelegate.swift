import AppKit

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panelManager: FloatingRulerManager?
    private var menu: StatusMenuController?
    private var hotKeyController: HotKeyController?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = RulerController(store: SettingsStore())
        let panelManager = FloatingRulerManager(controller: controller)
        let menu = StatusMenuController(controller: controller, floatingRulerManager: panelManager)
        self.panelManager = panelManager
        self.menu = menu
        controller.connect(panel: panelManager.primaryPanel, menu: menu)
        let hotKeyController = HotKeyController(
            toggleVisibility: controller.toggleVisibility,
            attachSide: panelManager.attachSideUnderCursor,
            deleteMarker: panelManager.deleteSelectedMarker,
            addHorizontalRule: { panelManager.addRule(axis: .horizontal) },
            addVerticalRule: { panelManager.addRule(axis: .vertical) },
            nextMarker: panelManager.selectNextMarker,
            moveLeft: { panelManager.nudgeSelectedMarker(axis: .horizontal, forward: false) },
            moveRight: { panelManager.nudgeSelectedMarker(axis: .horizontal, forward: true) },
            moveUp: { panelManager.nudgeSelectedMarker(axis: .vertical, forward: false) },
            moveDown: { panelManager.nudgeSelectedMarker(axis: .vertical, forward: true) },
            clearSelection: panelManager.clearMarkerSelection
        )
        self.hotKeyController = hotKeyController
        hotKeyController.register()
        panelManager.onKeyboardContextChanged = { [weak hotKeyController] active in
            guard let hotKeyController else { return }
            hotKeyController.setRulerKeysEnabled(active)
            hotKeyController.setDeleteEnabled(active)
        }
        panelManager.primaryPanel.setVisible(true)
    }
}
