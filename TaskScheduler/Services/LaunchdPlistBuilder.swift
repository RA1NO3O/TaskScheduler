import Foundation

enum LaunchdPlistBuilder {
    static func makePlist(
        for task: ScheduledTask,
        runnerPath: String,
        suppressRunAtLoad: Bool = false
    ) -> [String: Any] {
        let runAtLoad: Bool
        if suppressRunAtLoad {
            runAtLoad = false
        } else {
            runAtLoad = task.trigger.kind == .atLogin && task.enabled
        }

        var plist: [String: Any] = [
            "Label": task.label,
            "ProgramArguments": [runnerPath],
            "RunAtLoad": runAtLoad,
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
            plist["ThrottleInterval"] = 10
        }

        return plist
    }

    /// Converts Foundation/Calendar weekday (Sunday = 1 … Saturday = 7)
    /// to launchd `Weekday` (Sunday = 0 … Saturday = 6).
    static func launchdWeekday(fromCalendarWeekday day: Int) -> Int {
        let clamped = max(1, min(7, day))
        return clamped - 1
    }

    static func calendarIntervals(for trigger: TaskTrigger, calendar: Calendar = .current) -> Any {
        let hour = calendar.component(.hour, from: trigger.startDate)
        let minute = calendar.component(.minute, from: trigger.startDate)

        switch trigger.kind {
        case .once:
            // launchd has no Year key; Month/Day/Hour/Minute would otherwise repeat yearly.
            // The runner records a once-done marker after the first execution.
            return [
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
            let days = trigger.weekdays.isEmpty
                ? [calendar.component(.weekday, from: trigger.startDate)]
                : trigger.weekdays
            return days.map { weekday -> [String: Int] in
                [
                    "Weekday": launchdWeekday(fromCalendarWeekday: weekday),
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
}
