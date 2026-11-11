import Foundation
import Observation

struct AppPreferencesData: Codable, Equatable {
    var logRetentionDays: Int = 30
    var defaultExecutablePath: String = "/bin/zsh"
}

@Observable
final class AppPreferences {
    var data: AppPreferencesData {
        didSet { save() }
    }

    init() {
        if let raw = try? Data(contentsOf: AppPaths.preferencesURL),
           let decoded = try? JSONDecoder().decode(AppPreferencesData.self, from: raw) {
            data = decoded
        } else {
            data = AppPreferencesData()
        }
    }

    private func save() {
        do {
            let encoded = try JSONEncoder().encode(data)
            try encoded.write(to: AppPaths.preferencesURL, options: .atomic)
        } catch {
            // Best-effort persistence.
        }
    }
}
