import AppKit
import RulerCore

@MainActor
final class StatusMenuController: NSObject, NSMenuDelegate {
    private struct CheckmarkSettings: Equatable {
        let alwaysVisible: Bool
        let appearInCapture: Bool
        let mode: RulerMode
        let sides: Set<RulerSide>
        let unit: RulerUnit
        let theme: RulerTheme

        init(_ settings: RulerSettings) {
            alwaysVisible = settings.alwaysVisible
            appearInCapture = settings.appearInCapture
            mode = settings.mode
            sides = settings.sides
            unit = settings.unit
            theme = settings.theme
        }
    }

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let controller: RulerController
    private weak var floatingRulerManager: FloatingRulerManager?
    private weak var floatingRulersMenu: NSMenu?
    private var checkableItems: [(item: NSMenuItem, isChecked: (CheckmarkSettings) -> Bool)] = []
    private var displayedCheckmarks: CheckmarkSettings?

    init(controller: RulerController, floatingRulerManager: FloatingRulerManager? = nil) {
        self.controller = controller
        self.floatingRulerManager = floatingRulerManager
        super.init()
        statusItem.button?.title = "Ruler"
        let menu = makeMenu()
        menu.delegate = self
        update(settings: controller.settings)
        statusItem.menu = menu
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
        let visibilityItem = item("Show/Hide Ruler", action: #selector(toggleVisibility), key: "t")
        visibilityItem.keyEquivalentModifierMask = [.option, .shift]
        menu.addItem(visibilityItem)
        let alwaysVisibleItem = checkableItem("Always Visible", action: #selector(toggleAlwaysVisible)) {
            $0.alwaysVisible
        }
        menu.addItem(alwaysVisibleItem)
        let captureItem = checkableItem("Show in Screenshots and Recordings", action: #selector(toggleAppearInCapture)) {
            $0.appearInCapture
        }
        menu.addItem(captureItem)
        menu.addItem(.separator())
        menu.addItem(item("Supported Features...", action: #selector(showSupportedFeatures)))
        menu.addItem(.separator())
        let modes = NSMenu(title: "Mode")
        for (title, mode) in [("Floating Panel", RulerMode.floating), ("Full Screen", .screenPinned)] {
            let item = checkableItem(title, action: #selector(setMode(_:))) { $0.mode == mode }
            item.representedObject = mode.rawValue
            modes.addItem(item)
        }
        let modeItem = NSMenuItem(title: "Mode", action: nil, keyEquivalent: "")
        modeItem.submenu = modes
        menu.addItem(modeItem)

        let sides = NSMenu(title: "Sides")
        for side in RulerSide.allCases {
            let item = checkableItem(side.rawValue.capitalized, action: #selector(toggleSide(_:))) {
                $0.sides.contains(side)
            }
            item.representedObject = side.rawValue
            sides.addItem(item)
        }
        let sidesItem = NSMenuItem(title: "Sides", action: nil, keyEquivalent: "")
        sidesItem.submenu = sides
        menu.addItem(sidesItem)

        let rules = NSMenu(title: "Rules")
        let horizontalRule = item("Add Horizontal Rule", action: #selector(addHorizontalRule), key: "h")
        horizontalRule.keyEquivalentModifierMask = [.option, .shift]
        rules.addItem(horizontalRule)
        let verticalRule = item("Add Vertical Rule", action: #selector(addVerticalRule), key: "v")
        verticalRule.keyEquivalentModifierMask = [.option, .shift]
        rules.addItem(verticalRule)
        rules.addItem(.separator())
        rules.addItem(item("Supported Features...", action: #selector(showSupportedFeatures)))
        let rulesItem = NSMenuItem(title: "Rules", action: nil, keyEquivalent: "")
        rulesItem.submenu = rules
        menu.addItem(rulesItem)

        let floatingRulers = NSMenu(title: "Floating Rulers")
        floatingRulers.addItem(item("Add Floating Ruler", action: #selector(addFloatingRuler)))
        let floatingRulersItem = NSMenuItem(title: "Floating Rulers", action: nil, keyEquivalent: "")
        floatingRulersItem.submenu = floatingRulers
        floatingRulersMenu = floatingRulers
        menu.addItem(floatingRulersItem)

        let units = NSMenu(title: "Units")
        for unit in RulerUnit.allCases {
            let item = checkableItem(unit.symbol, action: #selector(setUnit(_:))) { $0.unit == unit }
            item.representedObject = unit.rawValue
            units.addItem(item)
        }
        let unitsItem = NSMenuItem(title: "Units", action: nil, keyEquivalent: "")
        unitsItem.submenu = units
        menu.addItem(unitsItem)

        let themes = NSMenu(title: "Theme")
        for theme in RulerTheme.allCases {
            let item = checkableItem(themeTitle(theme), action: #selector(setTheme(_:))) { $0.theme == theme }
            item.representedObject = theme.rawValue
            themes.addItem(item)
        }
        let themeItem = NSMenuItem(title: "Theme", action: nil, keyEquivalent: "")
        themeItem.submenu = themes
        menu.addItem(themeItem)

        menu.addItem(.separator())
        let clearMenu = NSMenu(title: "Clear")
        clearMenu.addItem(item("Horizontal Lines", action: #selector(clearHorizontalLines)))
        clearMenu.addItem(item("Vertical Lines", action: #selector(clearVerticalLines)))
        clearMenu.addItem(item("Overlays", action: #selector(clearOverlays)))
        clearMenu.addItem(item("All", action: #selector(clearAllAnnotations)))
        let clearItem = NSMenuItem(title: "Clear", action: nil, keyEquivalent: "")
        clearItem.submenu = clearMenu
        menu.addItem(clearItem)
        menu.addItem(item("Reset Settings", action: #selector(reset)))
        menu.addItem(item("Quit RulerOverlay", action: #selector(quit), key: "q"))
        return menu
    }

    @objc private func setMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let mode = RulerMode(rawValue: raw) else { return }
        controller.dispatch(.setMode(mode))
    }

    @objc private func toggleSide(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let side = RulerSide(rawValue: raw) else { return }
        controller.dispatch(.toggleSide(side))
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

    @objc private func setUnit(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let unit = RulerUnit(rawValue: raw) else { return }
        controller.dispatch(.setUnit(unit))
    }

    private func themeTitle(_ theme: RulerTheme) -> String {
        switch theme {
        case .apple: "Apple"
        case .cyberpunk: "Cyberpunk"
        case .brutalism: "Brutalism"
        case .minimal: "Minimal"
        case .windows: "Windows Style"
        case .cartoon: "Cartoon Style"
        case .architect: "Architect Style"
        case .invisible: "Invisible"
        }
    }

    @objc private func setTheme(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let theme = RulerTheme(rawValue: raw) else { return }
        controller.dispatch(.setTheme(theme))
    }

    @objc private func toggleVisibility() { controller.toggleVisibility() }
    @objc private func toggleAlwaysVisible() { controller.dispatch(.toggleAlwaysVisible) }
    @objc private func toggleAppearInCapture() { controller.dispatch(.toggleAppearInCapture) }
    @objc private func addHorizontalRule() { controller.addRule(axis: .horizontal) }
    @objc private func addVerticalRule() { controller.addRule(axis: .vertical) }
    @objc private func showSupportedFeatures() {
        let features = [
            "Modes: Floating Panel, Full Screen (screen-pinned)",
            "Sides: top, bottom, left, right, toggled independently",
            "Units: px, pt, mm, cm, in",
            "Markers: click or drag on a ruler to add and move a marker, clear all",
            "Drag measurements: Shift-drag along a ruler to measure a span",
            "Perpendicular drag: pull away from a ruler to create a line at the fixed value",
            "Floating Rulers: add or remove independent panels",
            "Clear submenu: remove horizontal lines, vertical lines, overlays, or all",
            "Themes: Apple, Cyberpunk, Brutalism, Minimal, Windows Style, Cartoon Style, Architect Style, Invisible",
            "Hover readout: live position under the pointer",
            "Hotkeys: Option+Shift+T show or hide, A attach side, H horizontal rule, V vertical rule",
            "Ruler keyboard: hover or select a marker, then Tab cycles markers, arrow keys nudge, Delete removes, Escape exits",
            "Click-through: mouse events ignored outside ruler bands",
            "Capture visibility: toggle to show the ruler in screenshots and screen recordings",
            "Always Visible: keep selected sides visible in Full Screen mode; turn off for screen-edge auto-hide"
        ]
        let alert = NSAlert()
        alert.messageText = "Supported Features"
        alert.informativeText = features.joined(separator: "\n")
        alert.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true)
        _ = alert.runModal()
    }
    @objc private func clearHorizontalLines() { controller.clearLines(axis: .horizontal) }
    @objc private func clearVerticalLines() { controller.clearLines(axis: .vertical) }
    @objc private func clearOverlays() { controller.clearOverlays() }
    @objc private func clearAllAnnotations() { controller.clearAllAnnotations() }
    @objc private func reset() { controller.dispatch(.reset) }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func addFloatingRuler() {
        floatingRulerManager?.addFloatingRuler()
    }

    @objc private func removeFloatingRuler(_ sender: NSMenuItem) {
        floatingRulerManager?.removeFloatingRuler(id: sender.tag)
    }

    func menuWillOpen(_ menu: NSMenu) {
        guard menu === floatingRulersMenu, let manager = floatingRulerManager else { return }
        while menu.items.count > 1 { menu.removeItem(at: menu.items.count - 1) }
        for ruler in manager.floatingRulers {
            let entry = item("Remove Ruler \(ruler.id)", action: #selector(removeFloatingRuler(_:)))
            entry.tag = ruler.id
            menu.addItem(entry)
        }
    }
}
