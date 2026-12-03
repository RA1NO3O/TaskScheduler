import Foundation

enum LabelDomain {
    static let fallback = "dev.ra1no3o.taskscheduler"

    /// Normalize reverse-DNS style domains used as LaunchAgent label prefixes.
    static func normalize(_ raw: String) -> String {
        var value = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: #"\s+"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))

        if value.isEmpty {
            return fallback
        }

        // Allow only reverse-DNS safe characters.
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789.-")
        value = String(value.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" })
        while value.contains("--") {
            value = value.replacingOccurrences(of: "--", with: "-")
        }
        value = value
            .trimmingCharacters(in: CharacterSet(charactersIn: "-."))
        if value.isEmpty {
            return fallback
        }
        return value
    }

    static func isValid(_ raw: String) -> Bool {
        let normalized = normalize(raw)
        let parts = normalized.split(separator: ".")
        guard parts.count >= 2 else { return false }
        return parts.allSatisfy { part in
            !part.isEmpty && part.first!.isLetter && part.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" }
        }
    }

    static func makeLabel(domain: String, taskID: UUID) -> String {
        "\(normalize(domain)).\(taskID.uuidString.lowercased())"
    }
}
