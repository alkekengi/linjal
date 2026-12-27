import AppKit
import WidgetKit

/// The app's side of the Control Center buttons in Controls/.
@MainActor
final class ControlCenterLink: NSObject {
    private var actions: [String: () -> Void] = [:]

    init(show: @escaping () -> Void, hide: @escaping () -> Void,
         addHorizontal: @escaping () -> Void, addVertical: @escaping () -> Void) {
        super.init()
        guard let appID = Bundle.main.bundleIdentifier else { return }
        actions = ["\(appID).show": show, "\(appID).hide": hide,
                   "\(appID).add-horizontal": addHorizontal, "\(appID).add-vertical": addVertical]
        for name in actions.keys {
            DistributedNotificationCenter.default().addObserver(
                self, selector: #selector(receive(_:)), name: .init(name), object: nil, suspensionBehavior: .deliverImmediately)
        }
    }

    @objc private func receive(_ notification: Notification) {
        actions[notification.name.rawValue]?()
    }

    /// Lets the switch in Control Center follow what happens in the app.
    static func report(isShown: Bool) {
        UserDefaults.standard.set(isShown, forKey: "linjal.shown")
        if #available(macOS 26.0, *) { ControlCenter.shared.reloadControls(ofKind: "linjal.shown") }
    }
}
