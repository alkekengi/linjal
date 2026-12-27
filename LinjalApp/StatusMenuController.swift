import AppKit
import LinjalCore

@MainActor
final class StatusMenuController: NSObject, NSMenuDelegate {
    private struct CheckmarkSettings: Equatable {
        let alwaysVisible: Bool
        let appearInCapture: Bool
        let mode: RulerMode
        let guidesLocked: Bool
        let currentColor: Int
        let guidesHidden: Bool

        init(_ settings: RulerSettings) {
            alwaysVisible = settings.alwaysVisible
            appearInCapture = settings.appearInCapture
            mode = settings.mode
            guidesLocked = settings.guidesLocked
            currentColor = settings.currentColor
            guidesHidden = settings.guidesHidden
        }
    }

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let controller: RulerController
    private weak var floatingRulerManager: FloatingRulerManager?
    private weak var floatingRulersMenu: NSMenu?
    private weak var clearMenu: NSMenu?
    private weak var visibilityItem: NSMenuItem?
    private let commands: AppCommands
    private var checkableItems: [(item: NSMenuItem, isChecked: (CheckmarkSettings) -> Bool)] = []
    private var displayedCheckmarks: CheckmarkSettings?

    init(controller: RulerController, commands: AppCommands, floatingRulerManager: FloatingRulerManager? = nil) {
        self.commands = commands
        self.controller = controller
        self.floatingRulerManager = floatingRulerManager
        super.init()
        statusItem.button?.image = MenuBarIcon.make()
        statusItem.button?.toolTip = "Linjal"
        statusItem.button?.setAccessibilityTitle("Linjal")
        let menu = makeMenu()
        menu.delegate = self
        update(settings: controller.settings)
        statusItem.menu = menu
    }

    /// The menu bar is the only sign left when everything is hidden: say so in the icon and in the command.
    func update(isVisible: Bool) {
        visibilityItem?.title = isVisible ? L("Hide Linjal") : L("Show Linjal")
        statusItem.button?.appearsDisabled = !isVisible
        statusItem.button?.toolTip = isVisible ? "Linjal" : L("Linjal (hidden)")
    }

    func update(settings: RulerSettings) {
        let checkmarks = CheckmarkSettings(settings)
        guard checkmarks != displayedCheckmarks else { return }

        for (item, isChecked) in checkableItems {
            let state: NSControl.StateValue = isChecked(checkmarks) ? .on : .off
            if item.state != state {
                item.state = state
            }
        }
        displayedCheckmarks = checkmarks
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        let visibilityItem = item(L("Hide Linjal"), action: #selector(toggleVisibility), key: "t")
        visibilityItem.keyEquivalentModifierMask = [.option, .shift]
        menu.addItem(visibilityItem)
        self.visibilityItem = visibilityItem
        let alwaysVisibleItem = checkableItem(L("Always Visible"), action: #selector(toggleAlwaysVisible)) {
            $0.alwaysVisible
        }
        menu.addItem(alwaysVisibleItem)
        let captureItem = checkableItem(L("Show in Screenshots and Recordings"), action: #selector(toggleAppearInCapture)) {
            $0.appearInCapture
        }
        menu.addItem(captureItem)
        menu.addItem(.separator())
        let modes = NSMenu(title: L("Mode"))
        for (title, mode) in [(L("Floating Panel"), RulerMode.floating), (L("Full Screen"), .screenPinned)] {
            let item = checkableItem(title, action: #selector(setMode(_:))) { $0.mode == mode }
            item.representedObject = mode.rawValue
            modes.addItem(item)
        }
        let modeItem = NSMenuItem(title: L("Mode"), action: nil, keyEquivalent: "")
        modeItem.submenu = modes
        menu.addItem(modeItem)

        let rules = NSMenu(title: L("Guides"))
        let horizontalRule = item(L("Add Horizontal Guide"), action: #selector(addHorizontalGuide), key: "h")
        horizontalRule.keyEquivalentModifierMask = [.option, .shift]
        rules.addItem(horizontalRule)
        let verticalRule = item(L("Add Vertical Guide"), action: #selector(addVerticalGuide), key: "v")
        verticalRule.keyEquivalentModifierMask = [.option, .shift]
        rules.addItem(verticalRule)
        rules.addItem(.separator())
        let lockItem = checkableItem(L("Lock Guides"), action: #selector(toggleGuidesLocked)) { $0.guidesLocked }
        lockItem.keyEquivalent = "l"
        lockItem.keyEquivalentModifierMask = [.option, .shift]
        rules.addItem(lockItem)
        let hideItem = checkableItem(L("Hide Guides"), action: #selector(toggleGuidesHidden)) { $0.guidesHidden }
        hideItem.keyEquivalent = "g"
        hideItem.keyEquivalentModifierMask = [.option, .shift]
        rules.addItem(hideItem)
        rules.addItem(.separator())
        let colors = NSMenu(title: L("Color for New Guides"))
        for (index, name) in RulerThemeStyle.guideColorNames.enumerated() {
            let entry = checkableItem(name, action: #selector(setCurrentColor(_:))) { $0.currentColor == index }
            entry.image = RulerThemeStyle.swatch(index)
            entry.tag = index
            colors.addItem(entry)
        }
        let colorsItem = NSMenuItem(title: L("Color for New Guides"), action: nil, keyEquivalent: "")
        colorsItem.submenu = colors
        rules.addItem(colorsItem)
        let rulesItem = NSMenuItem(title: L("Guides"), action: nil, keyEquivalent: "")
        rulesItem.submenu = rules
        menu.addItem(rulesItem)

        let floatingRulers = NSMenu(title: L("Floating Rulers"))
        floatingRulers.addItem(item(L("Add Floating Ruler"), action: #selector(addFloatingRuler)))
        let floatingRulersItem = NSMenuItem(title: L("Floating Rulers"), action: nil, keyEquivalent: "")
        floatingRulersItem.submenu = floatingRulers
        floatingRulersMenu = floatingRulers
        floatingRulers.delegate = self
        menu.addItem(floatingRulersItem)

        menu.addItem(.separator())
        let clearMenu = NSMenu(title: L("Clear"))
        clearMenu.autoenablesItems = false
        clearMenu.delegate = self
        self.clearMenu = clearMenu
        updateClearMenu()
        let clearItem = NSMenuItem(title: L("Clear"), action: nil, keyEquivalent: "")
        clearItem.submenu = clearMenu
        menu.addItem(clearItem)
        menu.addItem(.separator())
        commands.items().forEach(menu.addItem)
        menu.addItem(.separator())
        menu.addItem(item(L("Quit Linjal"), action: #selector(quit), key: "q"))
        return menu
    }

    @objc private func setMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let mode = RulerMode(rawValue: raw) else { return }
        controller.dispatch(.setMode(mode))
    }

    private func item(_ title: String, action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    private func checkableItem(
        _ title: String,
        action: Selector,
        isChecked: @escaping (CheckmarkSettings) -> Bool
    ) -> NSMenuItem {
        let item = item(title, action: action)
        checkableItems.append((item, isChecked))
        return item
    }

    @objc private func toggleVisibility() { controller.toggleVisibility() }
    @objc private func toggleAlwaysVisible() { controller.dispatch(.toggleAlwaysVisible) }
    @objc private func toggleAppearInCapture() { controller.dispatch(.toggleAppearInCapture) }
    @objc private func addHorizontalGuide() { floatingRulerManager?.addGuide(axis: .horizontal, centered: true) }
    @objc private func addVerticalGuide() { floatingRulerManager?.addGuide(axis: .vertical, centered: true) }
    @objc private func setCurrentColor(_ sender: NSMenuItem) { controller.dispatch(.setCurrentColor(sender.tag)) }
    @objc private func toggleGuidesLocked() { controller.dispatch(.toggleGuidesLocked) }
    @objc private func toggleGuidesHidden() { controller.dispatch(.toggleGuidesHidden) }
    @objc private func clearHorizontalLines() { floatingRulerManager?.clearEverywhere(.clearLines(sides: [.top, .bottom])) }
    @objc private func clearVerticalLines() { floatingRulerManager?.clearEverywhere(.clearLines(sides: [.left, .right])) }
    @objc private func clearMeasurements() { floatingRulerManager?.clearEverywhere(.clearMeasurements) }
    @objc private func clearAllAnnotations() { floatingRulerManager?.clearEverywhere(.clearAllAnnotations) }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func addFloatingRuler() {
        floatingRulerManager?.addFloatingRuler()
    }

    @objc private func removeFloatingRuler(_ sender: NSMenuItem) {
        floatingRulerManager?.removeFloatingRuler(id: sender.tag)
    }

    /// One entry per display and floating ruler, then what applies to all of them.
    private func updateClearMenu() {
        guard let clearMenu else { return }
        clearMenu.removeAllItems()
        let targets = floatingRulerManager?.clearTargets ?? []
        for target in targets {
            let entry = item(target.name, action: #selector(clearTarget(_:)))
            entry.representedObject = target.panel
            entry.isEnabled = !target.isEmpty
            clearMenu.addItem(entry)
        }
        clearMenu.addItem(.separator())
        let hasGuides = { (axis: GuideAxis) in targets.contains { $0.panel.settings.guides.contains { $0.axis == axis } } }
        for (title, action, enabled) in [
            (L("All Horizontal Lines"), #selector(clearHorizontalLines), hasGuides(.horizontal) || hasMeasurements(targets, [.top, .bottom])),
            (L("All Vertical Lines"), #selector(clearVerticalLines), hasGuides(.vertical) || hasMeasurements(targets, [.left, .right])),
            (L("All Measurements"), #selector(clearMeasurements), hasMeasurements(targets, RulerSide.allCases)),
            (L("Everything"), #selector(clearAllAnnotations), targets.contains { !$0.isEmpty })
        ] {
            let entry = item(title, action: action)
            entry.isEnabled = enabled
            clearMenu.addItem(entry)
        }
    }

    private func hasMeasurements(_ targets: [(name: String, isEmpty: Bool, panel: RulerPanel)], _ sides: [RulerSide]) -> Bool {
        targets.contains { $0.panel.settings.measurements.contains { sides.contains($0.side) } }
    }

    @objc private func clearTarget(_ sender: NSMenuItem) {
        guard let panel = sender.representedObject as? RulerPanel else { return }
        floatingRulerManager?.clear(panel)
    }

    func menuWillOpen(_ menu: NSMenu) {
        if menu === clearMenu { updateClearMenu() }
        guard menu === floatingRulersMenu, let manager = floatingRulerManager else { return }
        while menu.items.count > 1 { menu.removeItem(at: menu.items.count - 1) }
        for ruler in manager.floatingRulers {
            let entry = item(L("Remove Ruler %@", String(ruler.id)), action: #selector(removeFloatingRuler(_:)))
            entry.tag = ruler.id
            menu.addItem(entry)
        }
    }
}
