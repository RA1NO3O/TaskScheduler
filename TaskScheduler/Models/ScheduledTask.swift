import Foundation

enum TriggerKind: String, Codable, CaseIterable, Identifiable, Sendable {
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

struct TaskTrigger: Codable, Equatable, Hashable, Sendable {
    var kind: TriggerKind = .daily
    /// Local date/time used for once / daily / weekly / monthly start.
    var startDate: Date = Date()
    /// Interval in seconds for `.interval`.
    var intervalSeconds: Int = 3600
    /// Weekdays 1...7 (Sunday = 1, Calendar convention) for weekly.
    /// Converted to launchd Weekday (Sunday = 0) when building the plist.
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

struct TaskAction: Codable, Equatable, Hashable, Sendable {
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

struct TaskConditions: Codable, Equatable, Hashable, Sendable {
    var requireACPower: Bool = false
    var requireNetwork: Bool = false
}

struct TaskSettings: Codable, Equatable, Hashable, Sendable {
    /// 0 means no timeout.
    var timeoutSeconds: Int = 0
    var restartOnFailure: Bool = false
    var maxRestarts: Int = 3
    var allowDemandStart: Bool = true
}

struct ScheduledTask: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: UUID
    var name: String
    var notes: String
    var enabled: Bool
    /// Reverse-DNS domain prefix for the LaunchAgent label.
    var labelDomain: String
    var trigger: TaskTrigger
    var action: TaskAction
    var conditions: TaskConditions
    var settings: TaskSettings
    var createdAt: Date
    var modifiedAt: Date

    var label: String {
        LabelDomain.makeLabel(domain: labelDomain, taskID: id)
    }

    init(
        id: UUID = UUID(),
        name: String? = nil,
        notes: String = "",
        enabled: Bool = true,
        labelDomain: String = AppPaths.defaultLabelDomain,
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
        self.labelDomain = LabelDomain.normalize(labelDomain)
        self.trigger = trigger
        self.action = action
        self.conditions = conditions
        self.settings = settings
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, name, notes, enabled, labelDomain, trigger, action, conditions, settings, createdAt, modifiedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        notes = try container.decode(String.self, forKey: .notes)
        enabled = try container.decode(Bool.self, forKey: .enabled)
        labelDomain = LabelDomain.normalize(
            try container.decodeIfPresent(String.self, forKey: .labelDomain) ?? AppPaths.defaultLabelDomain
        )
        trigger = try container.decode(TaskTrigger.self, forKey: .trigger)
        action = try container.decode(TaskAction.self, forKey: .action)
        conditions = try container.decode(TaskConditions.self, forKey: .conditions)
        settings = try container.decode(TaskSettings.self, forKey: .settings)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        modifiedAt = try container.decode(Date.self, forKey: .modifiedAt)
    }
}

struct RunRecord: Codable, Identifiable, Equatable, Hashable, Sendable {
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
