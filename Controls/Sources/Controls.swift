import AppIntents
import AppKit
import SwiftUI
import WidgetKit

// Control Center buttons. The extension is sandboxed and does nothing by itself:
// it sends a command to Linjal, opening it first if needed. ControlCenterLink in the app listens to the same names.

/// The extension's identifier is the app's one followed by ".controls".
private let appID = String((Bundle.main.bundleIdentifier ?? "").dropLast(".controls".count))

private func isRunning() -> Bool {
    !NSRunningApplication.runningApplications(withBundleIdentifier: appID).isEmpty
}

/// Written by the app, readable here thanks to an entitlement.
private func isShown() -> Bool {
    CFPreferencesAppSynchronize(appID as CFString)
    return isRunning() && (CFPreferencesCopyAppValue("linjal.shown" as CFString, appID as CFString) as? Bool ?? false)
}

private func send(_ command: String) async throws {
    if !isRunning() {
        // Linjal.app/Contents/PlugIns/LinjalControls.appex
        let app = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        _ = try await NSWorkspace.shared.openApplication(at: app, configuration: configuration)
        try await Task.sleep(for: .seconds(1))
    }
    DistributedNotificationCenter.default().postNotificationName(
        .init("\(appID).\(command)"), object: nil, userInfo: nil, deliverImmediately: true)
}

struct ShowRulers: SetValueIntent {
    static let title: LocalizedStringResource = "Show Rulers"
    static let description = IntentDescription("Shows or hides Linjal's rulers and guides.")
    @Parameter(title: "Shown") var value: Bool

    func perform() async throws -> some IntentResult {
        // Hiding must not open the app.
        guard value || isRunning() else { return .result() }
        try await send(value ? "show" : "hide")
        // The switch is redrawn right after: wait for the app to answer.
        for _ in 0..<30 where isShown() != value { try await Task.sleep(for: .milliseconds(100)) }
        return .result()
    }
}

struct AddHorizontalGuide: AppIntent {
    static let title: LocalizedStringResource = "Add Horizontal Guide"
    static let description = IntentDescription("Adds a horizontal guide in the middle of the display.")

    func perform() async throws -> some IntentResult {
        try await send("add-horizontal")
        return .result()
    }
}

struct AddVerticalGuide: AppIntent {
    static let title: LocalizedStringResource = "Add Vertical Guide"
    static let description = IntentDescription("Adds a vertical guide in the middle of the display.")

    func perform() async throws -> some IntentResult {
        try await send("add-vertical")
        return .result()
    }
}

struct ShowRulersControl: ControlWidget {
    struct Provider: ControlValueProvider {
        let previewValue = true
        func currentValue() async throws -> Bool { isShown() }
    }

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "linjal.shown", provider: Provider()) { isOn in
            ControlWidgetToggle("Rulers", isOn: isOn, action: ShowRulers()) { isOn in
                Label(isOn ? "Shown" : "Hidden", systemImage: "ruler")
            }
        }
        .displayName("Rulers")
        .description("Shows or hides Linjal's rulers and guides.")
    }
}

struct AddHorizontalGuideControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "Linjal.add-horizontal") {
            ControlWidgetButton(action: AddHorizontalGuide()) {
                Label("Horizontal Guide", systemImage: "arrow.up.and.line.horizontal.and.arrow.down")
            }
        }
        .displayName("Horizontal Guide")
        .description("Adds a horizontal guide in the middle of the display.")
    }
}

struct AddVerticalGuideControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "Linjal.add-vertical") {
            ControlWidgetButton(action: AddVerticalGuide()) {
                Label("Vertical Guide", systemImage: "arrow.left.and.line.vertical.and.arrow.right")
            }
        }
        .displayName("Vertical Guide")
        .description("Adds a vertical guide in the middle of the display.")
    }
}

@main
struct LinjalControls: WidgetBundle {
    var body: some Widget {
        ShowRulersControl()
        AddHorizontalGuideControl()
        AddVerticalGuideControl()
    }
}
