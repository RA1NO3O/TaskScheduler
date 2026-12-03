import Foundation

enum TaskValidationError: LocalizedError {
    case invalidExecutable(String)
    case invalidWorkingDirectory(String)
    case onceInPast
    case invalidLabelDomain(String)
    case invalidNetworkProbeHost(String)

    var errorDescription: String? {
        switch self {
        case .invalidExecutable(let path):
            return L10n.string("error.invalid_executable", path)
        case .invalidWorkingDirectory(let path):
            return L10n.string("error.invalid_working_directory", path)
        case .onceInPast:
            return L10n.string("error.once_in_past")
        case .invalidLabelDomain(let domain):
            return L10n.string("error.invalid_label_domain", domain)
        case .invalidNetworkProbeHost(let host):
            return L10n.string("error.invalid_network_probe", host)
        }
    }
}

enum TaskValidation {
    /// Hostnames / IPv4 / IPv6 literals safe to pass to `ping` without a shell.
    static func sanitizeNetworkProbeHost(_ host: String) -> String? {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 253 else { return nil }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-:"))
        guard trimmed.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        return trimmed
    }

    static func validateExecutable(_ path: String) throws {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        var isDirectory: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: trimmed, isDirectory: &isDirectory)
        guard exists, !isDirectory.boolValue else {
            throw TaskValidationError.invalidExecutable(trimmed)
        }
        guard FileManager.default.isExecutableFile(atPath: trimmed) else {
            throw TaskValidationError.invalidExecutable(trimmed)
        }
    }

    static func validateWorkingDirectory(_ path: String) throws {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var isDirectory: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: trimmed, isDirectory: &isDirectory)
        guard exists, isDirectory.boolValue else {
            throw TaskValidationError.invalidWorkingDirectory(trimmed)
        }
    }

    /// Once triggers use minute precision (launchd has no seconds). Reject enabled tasks
    /// whose scheduled minute is not strictly in the future.
    static func validateOnceSchedule(_ trigger: TaskTrigger, enabled: Bool, now: Date = Date()) throws {
        guard enabled, trigger.kind == .once else { return }
        let calendar = Calendar.current
        let scheduled = calendar.date(
            from: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: trigger.startDate)
        ) ?? trigger.startDate
        let current = calendar.date(
            from: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: now)
        ) ?? now
        if scheduled <= current {
            throw TaskValidationError.onceInPast
        }
    }

    static func validateForInstall(_ task: ScheduledTask) throws {
        if !LabelDomain.isValid(task.labelDomain) {
            throw TaskValidationError.invalidLabelDomain(task.labelDomain)
        }
        try validateExecutable(task.action.executablePath)
        try validateWorkingDirectory(task.action.workingDirectory)
        try validateOnceSchedule(task.trigger, enabled: task.enabled)
    }
}
