import Foundation
import Testing
@testable import TaskScheduler

struct LaunchdPlistBuilderTests {
    @Test func disabledAtLoginDoesNotSetRunAtLoad() {
        let task = ScheduledTask(
            enabled: false,
            trigger: TaskTrigger(kind: .atLogin),
            action: TaskAction(executablePath: "/bin/echo")
        )
        let plist = LaunchdPlistBuilder.makePlist(for: task, runnerPath: "/tmp/runner.sh")
        #expect(plist["RunAtLoad"] as? Bool == false)
        #expect(plist["Label"] as? String == task.label)
    }

    @Test func enabledAtLoginSetsRunAtLoad() {
        let task = ScheduledTask(
            enabled: true,
            trigger: TaskTrigger(kind: .atLogin),
            action: TaskAction(executablePath: "/bin/echo")
        )
        let plist = LaunchdPlistBuilder.makePlist(for: task, runnerPath: "/tmp/runner.sh")
        #expect(plist["RunAtLoad"] as? Bool == true)
    }

    @Test func suppressRunAtLoadOverridesAtLogin() {
        let task = ScheduledTask(
            enabled: true,
            trigger: TaskTrigger(kind: .atLogin),
            action: TaskAction(executablePath: "/bin/echo")
        )
        let plist = LaunchdPlistBuilder.makePlist(
            for: task,
            runnerPath: "/tmp/runner.sh",
            suppressRunAtLoad: true
        )
        #expect(plist["RunAtLoad"] as? Bool == false)
    }

    @Test func intervalMapsToStartInterval() {
        var trigger = TaskTrigger(kind: .interval)
        trigger.intervalSeconds = 120
        let task = ScheduledTask(trigger: trigger, action: TaskAction(executablePath: "/bin/echo"))
        let plist = LaunchdPlistBuilder.makePlist(for: task, runnerPath: "/tmp/runner.sh")
        #expect(plist["StartInterval"] as? Int == 120)
        #expect(plist["StartCalendarInterval"] == nil)
    }

    @Test func dailyMapsHourAndMinute() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let date = calendar.date(from: DateComponents(year: 2026, month: 1, day: 2, hour: 8, minute: 30))!
        let trigger = TaskTrigger(kind: .daily, startDate: date)
        let intervals = LaunchdPlistBuilder.calendarIntervals(for: trigger, calendar: calendar) as? [String: Int]
        #expect(intervals?["Hour"] == 8)
        #expect(intervals?["Minute"] == 30)
        #expect(intervals?["Day"] == nil)
    }

    @Test func weeklyConvertsCalendarWeekdaysToLaunchd() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let date = calendar.date(from: DateComponents(year: 2026, month: 1, day: 2, hour: 9, minute: 15))!
        // Calendar: Sunday=1, Monday=2, Wednesday=4, Friday=6, Saturday=7
        let trigger = TaskTrigger(kind: .weekly, startDate: date, weekdays: [1, 2, 4, 6, 7])
        let intervals = LaunchdPlistBuilder.calendarIntervals(for: trigger, calendar: calendar) as? [[String: Int]]
        #expect(intervals?.count == 5)
        // launchd: Sunday=0, Monday=1, Wednesday=3, Friday=5, Saturday=6
        #expect(intervals?.map { $0["Weekday"]! }.sorted() == [0, 1, 3, 5, 6])
    }

    @Test func launchdWeekdayMapping() {
        #expect(LaunchdPlistBuilder.launchdWeekday(fromCalendarWeekday: 1) == 0) // Sunday
        #expect(LaunchdPlistBuilder.launchdWeekday(fromCalendarWeekday: 2) == 1) // Monday
        #expect(LaunchdPlistBuilder.launchdWeekday(fromCalendarWeekday: 7) == 6) // Saturday
    }

    @Test func onceOmitsYearKey() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let date = calendar.date(from: DateComponents(year: 2026, month: 3, day: 15, hour: 14, minute: 45))!
        let trigger = TaskTrigger(kind: .once, startDate: date)
        let intervals = LaunchdPlistBuilder.calendarIntervals(for: trigger, calendar: calendar) as? [String: Int]
        #expect(intervals?["Year"] == nil)
        #expect(intervals?["Month"] == 3)
        #expect(intervals?["Day"] == 15)
        #expect(intervals?["Hour"] == 14)
        #expect(intervals?["Minute"] == 45)
    }

    @Test func restartOnFailureAddsKeepAlive() {
        var settings = TaskSettings()
        settings.restartOnFailure = true
        let task = ScheduledTask(action: TaskAction(executablePath: "/bin/echo"), settings: settings)
        let plist = LaunchdPlistBuilder.makePlist(for: task, runnerPath: "/tmp/runner.sh")
        let keepAlive = plist["KeepAlive"] as? [String: Bool]
        #expect(keepAlive?["SuccessfulExit"] == false)
        #expect(plist["ThrottleInterval"] as? Int == 10)
    }
}

struct TaskFilterTests {
    @Test func filterMatchesEnabledAndDisabled() {
        let enabled = ScheduledTask(enabled: true)
        let disabled = ScheduledTask(enabled: false)
        #expect(TaskFilter.all.matches(enabled))
        #expect(TaskFilter.all.matches(disabled))
        #expect(TaskFilter.enabled.matches(enabled))
        #expect(!TaskFilter.enabled.matches(disabled))
        #expect(TaskFilter.disabled.matches(disabled))
        #expect(!TaskFilter.disabled.matches(enabled))
    }
}
