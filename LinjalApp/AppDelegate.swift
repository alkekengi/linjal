import AppKit

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panelManager: FloatingRulerManager?
    private var menu: StatusMenuController?
    private var hotKeyController: HotKeyController?
    private var controller: RulerController?
    private var controlCenterLink: ControlCenterLink?

    static func main() {
        applyTextDirection()
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    /// AppKit mirrors menus and windows by itself only when the whole Mac is in Hebrew, not when Linjal alone is.
    /// It reads this before the application object exists.
    static func applyTextDirection() {
        let language = Bundle.main.preferredLocalizations.first ?? "en"
        if NSLocale.characterDirection(forLanguage: language) == .rightToLeft {
            UserDefaults.standard.set(true, forKey: "AppleTextDirection")
        } else {
            UserDefaults.standard.removeObject(forKey: "AppleTextDirection")
        }
    }

    /// Opening the app while it is already running brings hidden rulers back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        controller?.showIfHidden()
        return false
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = RulerController(store: SettingsStore())
        let panelManager = FloatingRulerManager(controller: controller)
        let settingsWindow = SettingsWindowController(controller: controller)
        let commands = AppCommands(openSettings: settingsWindow.show)
        let menu = StatusMenuController(controller: controller, commands: commands, floatingRulerManager: panelManager)
        NSApp.mainMenu = commands.makeMainMenu()
        self.controller = controller
        self.panelManager = panelManager
        self.menu = menu
        controller.connect(panel: panelManager.primaryPanel, menu: menu)
        let hotKeyController = HotKeyController(
            toggleVisibility: controller.toggleVisibility,
            attachSide: panelManager.attachSideUnderCursor,
            deleteGuide: panelManager.deleteSelectedGuide,
            addHorizontalGuide: { panelManager.addGuide(axis: .horizontal) },
            addVerticalGuide: { panelManager.addGuide(axis: .vertical) },
            nextGuide: panelManager.selectNextGuide,
            moveLeft: { panelManager.nudgeSelectedGuide(axis: .horizontal, forward: false) },
            moveRight: { panelManager.nudgeSelectedGuide(axis: .horizontal, forward: true) },
            moveUp: { panelManager.nudgeSelectedGuide(axis: .vertical, forward: false) },
            moveDown: { panelManager.nudgeSelectedGuide(axis: .vertical, forward: true) },
            clearSelection: panelManager.clearSelection,
            toggleGuidesLocked: { controller.dispatch(.toggleGuidesLocked) },
            toggleGuidesHidden: { controller.dispatch(.toggleGuidesHidden) }
        )
        self.hotKeyController = hotKeyController
        hotKeyController.register()
        panelManager.onKeyboardContextChanged = { [weak hotKeyController] active in
            guard let hotKeyController else { return }
            hotKeyController.setRulerKeysEnabled(active)
            hotKeyController.setDeleteEnabled(active)
        }
        panelManager.primaryPanel.setVisible(true)
        controlCenterLink = ControlCenterLink(
            show: controller.showIfHidden, hide: controller.hideIfShown,
            addHorizontal: { panelManager.addGuide(axis: .horizontal, centered: true) },
            addVertical: { panelManager.addGuide(axis: .vertical, centered: true) }
        )
        controller.onVisibilityChanged = ControlCenterLink.report
        ControlCenterLink.report(isShown: true)
    }
}
