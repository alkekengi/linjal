import AppKit

/// The standard commands of a Mac app, shared by the menu bar icon's menu and the app menu.
@MainActor
final class AppCommands: NSObject {
    private let openSettingsWindow: () -> Void
    private let updateChecker = UpdateChecker()

    init(openSettings: @escaping () -> Void) {
        openSettingsWindow = openSettings
    }

    func items() -> [NSMenuItem] {
        [item(L("About Linjal"), #selector(showAbout)),
         item(L("Check for Updates…"), #selector(checkForUpdates)),
         item(L("Settings…"), #selector(openSettings), key: ",")]
    }

    /// Linjal has no Dock icon, so this menu is never seen, but its shortcuts work while one of its windows is active.
    func makeMainMenu() -> NSMenu {
        let app = NSMenu(title: "Linjal")
        items().forEach(app.addItem)
        app.addItem(.separator())
        app.addItem(NSMenuItem(title: L("Quit Linjal"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        let window = NSMenu(title: L("Window"))
        window.addItem(NSMenuItem(title: L("Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        let main = NSMenu()
        for submenu in [app, window] {
            let entry = NSMenuItem()
            entry.submenu = submenu
            main.addItem(entry)
        }
        return main
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc func openSettings() { openSettingsWindow() }

    @objc func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: NSAttributedString(
                string: L("Rulers and guides for your whole screen."),
                attributes: [.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize), .foregroundColor: NSColor.labelColor,
                             .paragraphStyle: { let style = NSMutableParagraphStyle(); style.alignment = .center; return style }()])
        ])
    }

    @objc func checkForUpdates() { updateChecker.check() }
}
