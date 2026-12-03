import Foundation
import Testing
@testable import TaskScheduler

struct RunnerGeneratorTests {
    @Test func timeoutUsesProcessGroupKill() throws {
        var settings = TaskSettings()
        settings.timeoutSeconds = 30
        let task = ScheduledTask(
            action: TaskAction(executablePath: "/bin/echo", arguments: "hi"),
            settings: settings
        )
        let url = try RunnerGenerator.writeRunner(for: task)
        defer { try? FileManager.default.removeItem(at: url) }
        let script = try String(contentsOf: url, encoding: .utf8)
        #expect(script.contains("setpgrp(0, 0)"))
        #expect(script.contains("kill \"TERM\""))
        #expect(script.contains("kill \"KILL\""))
        #expect(script.contains("</dev/null"))
    }

    @Test func restartOnFailureUsesNonZeroConditionExit() throws {
        var settings = TaskSettings()
        settings.restartOnFailure = true
        settings.maxRestarts = 3
        var conditions = TaskConditions()
        conditions.requireNetwork = true
        let task = ScheduledTask(
            action: TaskAction(executablePath: "/bin/echo"),
            conditions: conditions,
            settings: settings
        )
        let url = try RunnerGenerator.writeRunner(for: task)
        defer { try? FileManager.default.removeItem(at: url) }
        let script = try String(contentsOf: url, encoding: .utf8)
        #expect(script.contains("TS_SKIPPED='network_required' TS_EXIT='75'"))
        #expect(script.contains("exit 75"))
        #expect(script.contains("max_restarts"))
    }

    @Test func withoutRestartConditionSkipExitsZero() throws {
        var conditions = TaskConditions()
        conditions.requireACPower = true
        let task = ScheduledTask(
            action: TaskAction(executablePath: "/bin/echo"),
            conditions: conditions,
            settings: TaskSettings(restartOnFailure: false)
        )
        let url = try RunnerGenerator.writeRunner(for: task)
        defer { try? FileManager.default.removeItem(at: url) }
        let script = try String(contentsOf: url, encoding: .utf8)
        #expect(script.contains("TS_SKIPPED='ac_power_required' TS_EXIT=''"))
        #expect(script.contains("exit 0"))
        #expect(!script.contains("exit 75"))
    }

    @Test func onceGuardAndAtomicHistoryPresent() throws {
        let task = ScheduledTask(
            trigger: TaskTrigger(kind: .once),
            action: TaskAction(executablePath: "/bin/echo")
        )
        let url = try RunnerGenerator.writeRunner(for: task)
        defer { try? FileManager.default.removeItem(at: url) }
        let script = try String(contentsOf: url, encoding: .utf8)
        #expect(script.contains("ONCE_DONE_FILE="))
        #expect(script.contains("once_already_ran"))
        #expect(script.contains("os.replace(tmp, path)"))
        #expect(script.contains("mark_once_done"))
    }

    @Test func networkProbeHostIsEmbedded() throws {
        var conditions = TaskConditions()
        conditions.requireNetwork = true
        let task = ScheduledTask(
            action: TaskAction(executablePath: "/bin/echo"),
            conditions: conditions
        )
        let url = try RunnerGenerator.writeRunner(for: task, networkProbeHost: "dns.google")
        defer { try? FileManager.default.removeItem(at: url) }
        let script = try String(contentsOf: url, encoding: .utf8)
        #expect(script.contains("'dns.google'"))
        #expect(!script.contains("1.1.1.1"))
    }
}
