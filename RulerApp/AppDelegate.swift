import AppKit

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: RulerController?
    private var panel: RulerPanel?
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
        let panel = RulerPanel()
        let menu = StatusMenuController(controller: controller)
        self.controller = controller
        self.panel = panel
        self.menu = menu
        panel.setMarkerHandlers(
            add: { [weak controller] side, points in controller?.addMarker(side: side, points: points) },
            select: { [weak controller] id in controller?.selectMarker(id) },
            move: { [weak controller] id, delta in controller?.dispatch(.moveMarker(id: id, pointsDelta: delta)) }
        )
        panel.setMeasurementHandler { [weak controller] side, start, end in
            controller?.addMeasurement(side: side, startPoints: start, endPoints: end)
        }
        panel.setMeasurementRemovalHandler { [weak controller] id in
            controller?.removeMeasurement(id: id)
        }
        controller.connect(panel: panel, menu: menu)
        panel.orderFrontRegardless()
        let hotKeyController = HotKeyController(
            toggleVisibility: { controller.toggleVisibility() },
            attachSide: { controller.attachSideUnderCursor() },
            deleteMarker: { controller.deleteSelectedMarker() },
            addHorizontalRule: { controller.addRule(axis: .horizontal) },
            addVerticalRule: { controller.addRule(axis: .vertical) }
        )
        self.hotKeyController = hotKeyController
        hotKeyController.register()
        controller.onSelectionChanged = { [weak hotKeyController] enabled in hotKeyController?.setDeleteEnabled(enabled) }
    }
}
