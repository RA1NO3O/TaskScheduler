import Foundation

enum L10n {
    static func string(_ key: String.LocalizationValue) -> String {
        String(localized: key)
    }

    static func string(_ key: String.LocalizationValue, _ args: CVarArg...) -> String {
        let format = String(localized: key)
        return String(format: format, locale: .current, arguments: args)
    }

    static var newTaskName: String { string("task.default_name") }

    static func yesNo(_ value: Bool) -> String {
        string(value ? "common.yes" : "common.no")
    }

    static func enabledLabel(_ enabled: Bool) -> String {
        string(enabled ? "status.enabled" : "status.disabled")
    }

    static func localizeSkipReason(_ reason: String) -> String {
        switch reason {
        case "ac_power_required":
            return string("skip.ac_power_required")
        case "network_required":
            return string("skip.network_required")
        case "invalid_working_directory":
            return string("skip.invalid_working_directory")
        case "once_already_ran":
            return string("skip.once_already_ran")
        case "max_restarts":
            return string("skip.max_restarts")
        case let value where value.hasPrefix("timeout:"):
            let seconds = value.split(separator: ":").last.map(String.init) ?? "?"
            return string("skip.timeout_format", seconds)
        default:
            return reason
        }
    }
}
