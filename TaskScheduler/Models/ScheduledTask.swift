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
        case .once: return "一次"
        case .daily: return "每天"
        case .weekly: return "每周"
        case .monthly: return "每月"
        case .interval: return "固定间隔"
        case .atLogin: return "登录时"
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
            return "一次 · \(startDate.formatted(date: .abbreviated, time: .shortened))"
        case .daily:
            return "每天 · \(time)"
        case .weekly:
            let names = weekdays.sorted().map { Self.weekdayName($0) }.joined(separator: "、")
            return "每周 \(names) · \(time)"
        case .monthly:
            return "每月 \(dayOfMonth) 日 · \(time)"
        case .interval:
            return "每 \(Self.formatInterval(intervalSeconds))"
        case .atLogin:
            return "登录时"
        }
    }

    private static func weekdayName(_ day: Int) -> String {
        let symbols = Calendar.current.weekdaySymbols
        let index = max(0, min(symbols.count - 1, day - 1))
        return symbols[index]
    }

    private static func formatInterval(_ seconds: Int) -> String {
        if seconds % 3600 == 0 {
            return "\(seconds / 3600) 小时"
        }
        if seconds % 60 == 0 {
            return "\(seconds / 60) 分钟"
        }
        return "\(seconds) 秒"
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
        "com.ra1n.taskscheduler.\(id.uuidString.lowercased())"
    }

    init(
        id: UUID = UUID(),
        name: String = "新建任务",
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
        self.name = name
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
            return "跳过：\(skippedReason)"
        }
        guard let exitCode else { return "运行中" }
        return exitCode == 0 ? "成功" : "失败 (\(exitCode))"
    }
}
