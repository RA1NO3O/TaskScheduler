import Foundation

enum LaunchdError: LocalizedError {
    case commandFailed(String)
    case invalidExecutable(String)
    case encodeFailed

    var errorDescription: String? {
        switch self {
        case .commandFailed(let message): return message
        case .invalidExecutable(let path): return L10n.string("error.invalid_executable", path)
        case .encodeFailed: return L10n.string("error.encode_failed")
        }
    }
}

struct LaunchdService {
    private var uid: uid_t { getuid() }
    private var domain: String { "gui/\(uid)" }

    func install(_ task: ScheduledTask) throws {
        guard FileManager.default.isExecutableFile(atPath: task.action.executablePath)
                || FileManager.default.fileExists(atPath: task.action.executablePath) else {
            throw LaunchdError.invalidExecutable(task.action.executablePath)
        }

        let runnerURL = try RunnerGenerator.writeRunner(for: task)
        let plist = try makePlist(for: task, runnerPath: runnerURL.path)
        let plistURL = AppPaths.plistURL(for: task.label)

        // Boot out existing job if present (ignore failure).
        _ = try? runLaunchctl(["bootout", "\(domain)/\(task.label)"])

        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: plistURL, options: .atomic)

        try runLaunchctl(["bootstrap", domain, plistURL.path])

        if task.enabled {
            try runLaunchctl(["enable", "\(domain)/\(task.label)"])
        } else {
            try runLaunchctl(["disable", "\(domain)/\(task.label)"])
        }
    }

    func uninstall(label: String) throws {
        _ = try? runLaunchctl(["bootout", "\(domain)/\(label)"])
        let plistURL = AppPaths.plistURL(for: label)
        if FileManager.default.fileExists(atPath: plistURL.path) {
            try FileManager.default.removeItem(at: plistURL)
        }
    }

    func setEnabled(_ enabled: Bool, label: String) throws {
        let action = enabled ? "enable" : "disable"
        try runLaunchctl([action, "\(domain)/\(label)"])
    }

    func kickstart(label: String) throws {
        try runLaunchctl(["kickstart", "-k", "\(domain)/\(label)"])
    }

    func isLoaded(label: String) -> Bool {
        (try? runLaunchctl(["print", "\(domain)/\(label)"])) != nil
    }

    private func makePlist(for task: ScheduledTask, runnerPath: String) throws -> [String: Any] {
        var plist: [String: Any] = [
            "Label": task.label,
            "ProgramArguments": [runnerPath],
            "RunAtLoad": task.trigger.kind == .atLogin,
            "StandardOutPath": AppPaths.logsDirectory.appendingPathComponent("\(task.id.uuidString.lowercased()).launchd.out").path,
            "StandardErrorPath": AppPaths.logsDirectory.appendingPathComponent("\(task.id.uuidString.lowercased()).launchd.err").path,
        ]

        if !task.action.workingDirectory.isEmpty {
            plist["WorkingDirectory"] = task.action.workingDirectory
        }

        if !task.action.environment.isEmpty {
            plist["EnvironmentVariables"] = task.action.environment
        }

        switch task.trigger.kind {
        case .interval:
            plist["StartInterval"] = max(1, task.trigger.intervalSeconds)
        case .atLogin:
            break
        case .once, .daily, .weekly, .monthly:
            plist["StartCalendarInterval"] = calendarIntervals(for: task.trigger)
        }

        if task.settings.restartOnFailure {
            plist["KeepAlive"] = [
                "SuccessfulExit": false
            ]
            // Soft-limit thrashing; launchd has ThrottleInterval.
            plist["ThrottleInterval"] = 10
        }

        return plist
    }

    private func calendarIntervals(for trigger: TaskTrigger) -> Any {
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: trigger.startDate)
        let minute = calendar.component(.minute, from: trigger.startDate)

        switch trigger.kind {
        case .once:
            return [
                "Year": calendar.component(.year, from: trigger.startDate),
                "Month": calendar.component(.month, from: trigger.startDate),
                "Day": calendar.component(.day, from: trigger.startDate),
                "Hour": hour,
                "Minute": minute,
            ]
        case .daily:
            return [
                "Hour": hour,
                "Minute": minute,
            ]
        case .weekly:
            let days = trigger.weekdays.isEmpty ? [calendar.component(.weekday, from: trigger.startDate)] : trigger.weekdays
            return days.map { weekday -> [String: Int] in
                [
                    "Weekday": weekday,
                    "Hour": hour,
                    "Minute": minute,
                ]
            }
        case .monthly:
            return [
                "Day": max(1, min(31, trigger.dayOfMonth)),
                "Hour": hour,
                "Minute": minute,
            ]
        case .interval, .atLogin:
            return [:]
        }
    }

    @discardableResult
    private func runLaunchctl(_ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = arguments

        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        try process.run()
        process.waitUntilExit()

        let outData = stdout.fileHandleForReading.readDataToEndOfFile()
        let errData = stderr.fileHandleForReading.readDataToEndOfFile()
        let outText = String(data: outData, encoding: .utf8) ?? ""
        let errText = String(data: errData, encoding: .utf8) ?? ""

        if process.terminationStatus != 0 {
            let message = errText.isEmpty ? outText : errText
            throw LaunchdError.commandFailed(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? L10n.string("error.launchctl_failed", arguments.joined(separator: " "), process.terminationStatus)
                : message)
        }
        return outText
    }
}
