import Foundation

enum TriggerKind: String, Codable, CaseIterable, Identifiable {
    case once
    case daily
    case weekly
    case monthly
    case interval
    case atLogin

    var id: String { rawValue }

    var title: String {
        switch self {
        case .once: return L10n.string("trigger.once")
        case .daily: return L10n.string("trigger.daily")
        case .weekly: return L10n.string("trigger.weekly")
        case .monthly: return L10n.string("trigger.monthly")
        case .interval: return L10n.string("trigger.interval")
        case .atLogin: return L10n.string("trigger.at_login")
        }
    }
}

struct TaskTrigger: Codable, Equatable, Hashable {
    var kind: TriggerKind = .daily
    /// Local date/time used for once / daily / weekly / monthly start.
    var startDate: Date = Date()
    /// Interval in seconds for `.interval`.
    var intervalSeconds: Int = 3600
    /// Weekdays 1...7 (Sunday = 1) for weekly.
    var weekdays: [Int] = [2]
    /// Day of month 1...31 for monthly.
    var dayOfMonth: Int = 1

    var summary: String {
        let time = startDate.formatted(date: .omitted, time: .shortened)
        switch kind {
        case .once:
            return L10n.string("trigger.summary.once", startDate.formatted(date: .abbreviated, time: .shortened))
        case .daily:
            return L10n.string("trigger.summary.daily", time)
        case .weekly:
            let names = ListFormatter.localizedString(
                byJoining: weekdays.sorted().map { Self.weekdayName($0) }
            )
            return L10n.string("trigger.summary.weekly", names, time)
        case .monthly:
            return L10n.string("trigger.summary.monthly", dayOfMonth, time)
        case .interval:
            return L10n.string("trigger.summary.interval", Self.formatInterval(intervalSeconds))
        case .atLogin:
            return L10n.string("trigger.summary.at_login")
        }
    }

    private static func weekdayName(_ day: Int) -> String {
        let symbols = Calendar.current.weekdaySymbols
        let index = max(0, min(symbols.count - 1, day - 1))
        return symbols[index]
    }

    private static func formatInterval(_ seconds: Int) -> String {
        if seconds % 3600 == 0 {
            return L10n.string("trigger.interval.hours", seconds / 3600)
        }
        if seconds % 60 == 0 {
            return L10n.string("trigger.interval.minutes", seconds / 60)
        }
        return L10n.string("trigger.interval.seconds", seconds)
    }
}

struct TaskAction: Codable, Equatable, Hashable {
    var executablePath: String = "/bin/echo"
    var arguments: String = "Hello from Task Scheduler"
    var workingDirectory: String = ""
    var environment: [String: String] = [:]

    var argumentList: [String] {
        arguments
            .split(whereSeparator: { $0.isNewline })
            .map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}

struct TaskConditions: Codable, Equatable, Hashable {
    var requireACPower: Bool = false
    var requireNetwork: Bool = false
}

struct TaskSettings: Codable, Equatable, Hashable {
    /// 0 means no timeout.
    var timeoutSeconds: Int = 0
    var restartOnFailure: Bool = false
    var maxRestarts: Int = 3
    var allowDemandStart: Bool = true
}

struct ScheduledTask: Codable, Identifiable, Equatable, Hashable {
    var id: UUID
    var name: String
    var notes: String
    var enabled: Bool
    var trigger: TaskTrigger
    var action: TaskAction
    var conditions: TaskConditions
    var settings: TaskSettings
    var createdAt: Date
    var modifiedAt: Date

    var label: String {
        "\(AppPaths.labelPrefix)\(id.uuidString.lowercased())"
    }

    init(
        id: UUID = UUID(),
        name: String? = nil,
        notes: String = "",
        enabled: Bool = true,
        trigger: TaskTrigger = TaskTrigger(),
        action: TaskAction = TaskAction(),
        conditions: TaskConditions = TaskConditions(),
        settings: TaskSettings = TaskSettings(),
        createdAt: Date = Date(),
        modifiedAt: Date = Date()
    ) {
        self.id = id
        self.name = name ?? L10n.newTaskName
        self.notes = notes
        self.enabled = enabled
        self.trigger = trigger
        self.action = action
        self.conditions = conditions
        self.settings = settings
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
    }
}

struct RunRecord: Codable, Identifiable, Equatable, Hashable {
    var id: UUID
    var taskID: UUID
    var startedAt: Date
    var endedAt: Date?
    var exitCode: Int?
    var skippedReason: String?
    var stdoutPath: String?
    var stderrPath: String?

    var statusText: String {
        if let skippedReason {
            return L10n.string("status.skipped_format", L10n.localizeSkipReason(skippedReason))
        }
        guard let exitCode else { return L10n.string("status.running") }
        return exitCode == 0
            ? L10n.string("status.success")
            : L10n.string("status.failed_format", exitCode)
    }
}
