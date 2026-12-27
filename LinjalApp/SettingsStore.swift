import Foundation
import LinjalCore

@MainActor
final class SettingsStore {
    private let defaults: UserDefaults
    private let key = "linjal.settings"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> RulerSettings {
        guard let data = defaults.data(forKey: key),
              let settings = try? JSONDecoder().decode(RulerSettings.self, from: data) else { return RulerSettings() }
        return settings
    }

    func save(_ settings: RulerSettings) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: key)
    }
}
