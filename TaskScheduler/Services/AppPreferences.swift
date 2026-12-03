import Foundation
import Observation

struct AppPreferencesData: Codable, Equatable, Sendable {
    var logRetentionDays: Int = 30
    var defaultExecutablePath: String = "/bin/zsh"
    /// Reverse-DNS domain used as LaunchAgent label prefix (without trailing task UUID).
    var defaultLabelDomain: String = AppPaths.defaultLabelDomain
    /// Host or IP used by the runner's network condition (`ping`).
    var networkProbeHost: String = "1.1.1.1"

    enum CodingKeys: String, CodingKey {
        case logRetentionDays, defaultExecutablePath, defaultLabelDomain, networkProbeHost
    }

    init(
        logRetentionDays: Int = 30,
        defaultExecutablePath: String = "/bin/zsh",
        defaultLabelDomain: String = AppPaths.defaultLabelDomain,
        networkProbeHost: String = "1.1.1.1"
    ) {
        self.logRetentionDays = logRetentionDays
        self.defaultExecutablePath = defaultExecutablePath
        self.defaultLabelDomain = defaultLabelDomain
        self.networkProbeHost = networkProbeHost
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        logRetentionDays = try container.decodeIfPresent(Int.self, forKey: .logRetentionDays) ?? 30
        defaultExecutablePath = try container.decodeIfPresent(String.self, forKey: .defaultExecutablePath) ?? "/bin/zsh"
        defaultLabelDomain = try container.decodeIfPresent(String.self, forKey: .defaultLabelDomain) ?? AppPaths.defaultLabelDomain
        networkProbeHost = try container.decodeIfPresent(String.self, forKey: .networkProbeHost) ?? "1.1.1.1"
    }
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

    /// Normalized probe host, falling back to Cloudflare DNS when invalid.
    var resolvedNetworkProbeHost: String {
        TaskValidation.sanitizeNetworkProbeHost(data.networkProbeHost) ?? "1.1.1.1"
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
