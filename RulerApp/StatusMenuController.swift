import AppKit
import RulerCore

@MainActor
final class StatusMenuController: NSObject {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let controller: RulerController

    init(controller: RulerController) {
        self.controller = controller
        super.init()
        statusItem.button?.title = "Ruler"
    }

    func update(settings: RulerSettings) {
        let menu = NSMenu()
        let visibilityItem = item("Show/Hide Ruler", action: #selector(toggleVisibility), key: "t")
        visibilityItem.keyEquivalentModifierMask = [.option, .shift]
        menu.addItem(visibilityItem)
        let alwaysVisibleItem = item("Always Visible", action: #selector(toggleAlwaysVisible))
        alwaysVisibleItem.state = settings.alwaysVisible ? .on : .off
        menu.addItem(alwaysVisibleItem)
        let captureItem = item("Show in Screenshots and Recordings", action: #selector(toggleAppearInCapture))
        captureItem.state = settings.appearInCapture ? .on : .off
        menu.addItem(captureItem)
        menu.addItem(.separator())
        menu.addItem(item("Supported Features...", action: #selector(showSupportedFeatures)))
        menu.addItem(.separator())
        let modes = NSMenu(title: "Mode")
        for (title, mode) in [("Floating Panel", RulerMode.floating), ("Full Screen", .screenPinned)] {
            let item = item(title, action: #selector(setMode(_:)))
            item.representedObject = mode.rawValue
            item.state = settings.mode == mode ? .on : .off
            modes.addItem(item)
        }
        let modeItem = NSMenuItem(title: "Mode", action: nil, keyEquivalent: "")
        modeItem.submenu = modes
        menu.addItem(modeItem)

        let sides = NSMenu(title: "Sides")
        for side in RulerSide.allCases {
            let item = item(side.rawValue.capitalized, action: #selector(toggleSide(_:)))
            item.representedObject = side.rawValue
            item.state = settings.sides.contains(side) ? .on : .off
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

        let units = NSMenu(title: "Units")
        for unit in RulerUnit.allCases {
            let item = item(unit.symbol, action: #selector(setUnit(_:)))
            item.representedObject = unit.rawValue
            item.state = settings.unit == unit ? .on : .off
            units.addItem(item)
        }
        let unitsItem = NSMenuItem(title: "Units", action: nil, keyEquivalent: "")
        unitsItem.submenu = units
        menu.addItem(unitsItem)

        let themes = NSMenu(title: "Theme")
        for theme in RulerTheme.allCases {
            let item = item(themeTitle(theme), action: #selector(setTheme(_:)))
            item.representedObject = theme.rawValue
            item.state = settings.theme == theme ? .on : .off
            themes.addItem(item)
        }
        let themeItem = NSMenuItem(title: "Theme", action: nil, keyEquivalent: "")
        themeItem.submenu = themes
        menu.addItem(themeItem)

        menu.addItem(.separator())
        menu.addItem(item("Clear Markers", action: #selector(clearMarkers)))
        menu.addItem(item("Clear Measurements", action: #selector(clearMeasurements)))
        menu.addItem(item("Reset Settings", action: #selector(reset)))
        menu.addItem(item("Quit RulerOverlay", action: #selector(quit), key: "q"))
        statusItem.menu = menu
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
    @objc private func clearMarkers() { controller.dispatch(.clearMarkers) }
    @objc private func clearMeasurements() { controller.dispatch(.clearMeasurements) }
    @objc private func reset() { controller.dispatch(.reset) }
    @objc private func quit() { NSApp.terminate(nil) }
}
