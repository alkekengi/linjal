import AppKit
import LinjalCore
import ServiceManagement
import SwiftUI

@MainActor
final class SettingsWindowController {
    private let model: SettingsModel
    private var window: NSWindow?

    init(controller: RulerController) {
        model = SettingsModel(controller: controller)
        controller.onSettingsChanged = { [weak model] in model?.settings = $0 }
    }

    func show() {
        model.refreshLoginItem()
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model)))
            window.title = L("Linjal Settings")
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            self.window = window
        }
        if let window, !window.isVisible { center(window) }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    /// In the middle of the display with the pointer, away from the rulers. The content is laid out first:
    /// until then the window has no size, and its corner would end up in the middle instead.
    private func center(_ window: NSWindow) {
        window.layoutIfNeeded()
        if let content = window.contentView { window.setContentSize(content.fittingSize) }
        let pointer = NSEvent.mouseLocation
        guard let area = (NSScreen.screens.first { $0.frame.contains(pointer) } ?? NSScreen.main)?.visibleFrame else { return }
        window.setFrameOrigin(NSPoint(x: (area.midX - window.frame.width / 2).rounded(),
                                      y: (area.midY - window.frame.height / 2).rounded()))
    }
}

@MainActor
final class SettingsModel: ObservableObject {
    @Published var settings: RulerSettings
    @Published var confirmsReset = false
    @Published private(set) var opensAtLogin = false
    @Published private(set) var loginError: String?
    private let controller: RulerController

    init(controller: RulerController) {
        self.controller = controller
        settings = controller.settings
    }

    func binding<Value>(_ path: KeyPath<RulerSettings, Value>, _ command: @escaping (Value) -> RulerCommand) -> Binding<Value> {
        Binding(get: { self.settings[keyPath: path] }, set: { self.controller.dispatch(command($0)) })
    }

    func side(_ side: RulerSide) -> Binding<Bool> {
        Binding(get: { self.settings.sides.contains(side) }, set: { _ in self.controller.dispatch(.toggleSide(side)) })
    }

    func reset() { controller.dispatch(.reset) }

    func refreshLoginItem() {
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }

    func setOpensAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = SMAppService.mainApp.status == .requiresApproval
                ? L("Allow Linjal in System Settings → General → Login Items.") : nil
        } catch {
            loginError = error.localizedDescription
        }
        refreshLoginItem()
    }
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel

    private static let shortcuts = [
        ("Show or hide everything", "⌥⇧T"), ("Show or hide guides", "⌥⇧G"), ("Lock guides", "⌥⇧L"),
        ("Horizontal guide under the pointer", "⌥⇧H"), ("Vertical guide under the pointer", "⌥⇧V"),
        ("Keep only the ruler under the pointer", "⌥⇧A")
    ]

    var body: some View {
        Form {
            Section("General") {
                Toggle("Open at login", isOn: Binding(get: { model.opensAtLogin }, set: { model.setOpensAtLogin($0) }))
                if let error = model.loginError {
                    Text(error).font(.caption).foregroundStyle(.secondary)
                }
                Toggle("Show in screenshots and recordings",
                       isOn: model.binding(\.appearInCapture) { _ in .toggleAppearInCapture })
            }
            Section("Rulers") {
                Toggle("Always visible", isOn: model.binding(\.alwaysVisible) { _ in .toggleAlwaysVisible })
                LabeledContent("Sides") {
                    // Two rows: in some languages the names do not fit in one.
                    LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)]) {
                        ForEach([RulerSide.top, .left, .bottom, .right], id: \.self) { side in
                            Toggle(L(side.rawValue.capitalized), isOn: model.side(side))
                                // One ruler always stays.
                                .disabled(model.settings.sides == [side])
                        }
                    }
                    .toggleStyle(.checkbox)
                }
                Picker("Units", selection: model.binding(\.unit) { .setUnit($0) }) {
                    ForEach(RulerUnit.allCases, id: \.self) { Text($0.symbol).tag($0) }
                }
                Picker("Theme", selection: model.binding(\.theme) { .setTheme($0) }) {
                    Text("Normal").tag(RulerTheme.normal)
                    Text("Invisible").tag(RulerTheme.invisible)
                }
                Toggle(isOn: model.binding(\.guidesSnap) { _ in .toggleGuidesSnap }) {
                    Text("Snap guides to the ruler")
                    Text("Guides stop at every whole px, pt or mm, 0.1 cm or 0.01 in.")
                }
                Picker("Color for new guides", selection: model.binding(\.currentColor) { .setCurrentColor($0) }) {
                    ForEach(RulerThemeStyle.guideColorNames.indices, id: \.self) { index in
                        Label { Text(RulerThemeStyle.guideColorNames[index]) } icon: {
                            Image(nsImage: RulerThemeStyle.swatch(index))
                        }.tag(index)
                    }
                }
            }
            Section("Shortcuts") {
                ForEach(Self.shortcuts, id: \.1) { name, keys in
                    HStack {
                        Text(L(name))
                        Spacer()
                        Text(keys).foregroundStyle(.secondary)
                    }
                }
            }
            Section {
                Button("Reset Settings…") { model.confirmsReset = true }
                    .confirmationDialog("Reset Linjal?", isPresented: $model.confirmsReset) {
                        Button("Reset", role: .destructive) { model.reset() }
                    } message: {
                        Text("Settings go back to the initial ones, and all guides and measurements on every display are removed.")
                    }
            }
        }
        .formStyle(.grouped)
        .frame(width: 500, height: 740)
    }
}
