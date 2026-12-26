import Foundation
import LinjalCore

@MainActor
final class SettingsStore {
    private let defaults: UserDefaults
    private let key = "ruler.settings.v8"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> RulerSettings {
        for candidate in [key, "ruler.settings.v7", "ruler.settings.v6", "ruler.settings.v5", "ruler.settings.v4", "ruler.settings.v3", "ruler.settings.v2"] {
            if let data = defaults.data(forKey: candidate),
               let settings = try? JSONDecoder().decode(RulerSettings.self, from: data),
                (1...4).contains(settings.sides.count) {
                return settings
            }
        }
        return RulerSettings()
    }

    func save(_ settings: RulerSettings) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: key)
    }
}
