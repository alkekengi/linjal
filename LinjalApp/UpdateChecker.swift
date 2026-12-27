import AppKit

/// Looks for a newer release on GitHub, only when asked. It downloads nothing: it opens the release page.
@MainActor
final class UpdateChecker {
    enum Outcome: Equatable {
        case upToDate, unavailable, failed(String)
        case available(version: String, page: URL)
    }

    private struct Release: Decodable {
        let tag_name: String
        let html_url: URL
    }

    private static let repository = "alkekengi/linjal"
    private var isChecking = false

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    func check() {
        guard !isChecking else { return }
        isChecking = true
        Task {
            let outcome: Outcome
            do {
                var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(Self.repository)/releases/latest")!)
                request.timeoutInterval = 15
                request.cachePolicy = .reloadIgnoringLocalCacheData
                let (data, response) = try await URLSession.shared.data(for: request)
                outcome = Self.outcome(status: (response as? HTTPURLResponse)?.statusCode ?? 0, data: data, current: Self.currentVersion)
            } catch {
                outcome = .failed(error.localizedDescription)
            }
            isChecking = false
            present(outcome)
        }
    }

    static func outcome(status: Int, data: Data, current: String) -> Outcome {
        // GitHub answers 404 when there is no release, or when the repository is private.
        if status == 404 { return .unavailable }
        guard status == 200, let release = try? JSONDecoder().decode(Release.self, from: data),
              release.html_url.scheme == "https", release.html_url.host == "github.com" else {
            return .failed(L("GitHub gave an unexpected answer (%@).", String(status)))
        }
        let version = release.tag_name.hasPrefix("v") ? String(release.tag_name.dropFirst()) : release.tag_name
        return isNewer(version, than: current) ? .available(version: version, page: release.html_url) : .upToDate
    }

    /// Compares number by number, so that 1.10 is newer than 1.9 and 1.0 equals 1.0.0.
    static func isNewer(_ version: String, than other: String) -> Bool {
        let (left, right) = (numbers(version), numbers(other))
        for index in 0..<max(left.count, right.count) {
            let (a, b) = (index < left.count ? left[index] : 0, index < right.count ? right[index] : 0)
            if a != b { return a > b }
        }
        return false
    }

    private static func numbers(_ version: String) -> [Int] {
        version.split(separator: ".").map { Int($0.prefix(while: \.isNumber)) ?? 0 }
    }

    private func present(_ outcome: Outcome) {
        let alert = NSAlert()
        var page: URL?
        switch outcome {
        case .upToDate:
            alert.messageText = L("Linjal is up to date")
            alert.informativeText = L("Version %@ is the latest one.", Self.currentVersion)
        case .available(let version, let url):
            page = url
            alert.messageText = L("Linjal %@ is available", version)
            alert.informativeText = L("You have version %@.", Self.currentVersion)
            alert.addButton(withTitle: L("Open Download Page"))
            alert.addButton(withTitle: L("Not Now"))
        case .unavailable:
            alert.messageText = L("No published version found")
            alert.informativeText = L("Linjal has no public releases to compare with yet.")
        case .failed(let reason):
            alert.alertStyle = .warning
            alert.messageText = L("Could not check for updates")
            alert.informativeText = reason
        }
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn, let page { NSWorkspace.shared.open(page) }
    }
}
