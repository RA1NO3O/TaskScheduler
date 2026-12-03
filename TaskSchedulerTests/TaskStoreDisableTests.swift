import Foundation
import Testing
@testable import TaskScheduler

@MainActor
struct TaskStoreDisableTests {
    private func makeStore(launchd: MockLaunchdClient) -> TaskStore {
        TaskStore(
            preferences: AppPreferences(),
            launchd: launchd,
            historyStore: HistoryStore(),
            indexURL: FileManager.default.temporaryDirectory.appendingPathComponent("ts-test-\(UUID().uuidString).json"),
            persistEnabled: false
        )
    }

    private func sampleTask(enabled: Bool = true) -> ScheduledTask {
        ScheduledTask(
            name: "Backup",
            enabled: enabled,
            labelDomain: "com.example.jobs",
            trigger: TaskTrigger(kind: .interval, intervalSeconds: 60),
            action: TaskAction(executablePath: "/bin/echo", arguments: "hi")
        )
    }

    @Test("Disabling a task installs with enabled=false and unloads it")
    func disableUsesSingleInstallPathAndUnloads() async throws {
        let launchd = MockLaunchdClient()
        let store = makeStore(launchd: launchd)
        let task = sampleTask(enabled: true)

        await store.upsert(task)
        #expect(store.tasks.count == 1)
        #expect(launchd.loadedLabels.contains(task.label))
        #expect(!launchd.disabledLabels.contains(task.label))

        launchd.clearCalls()
        await store.setEnabled(false, for: task)

        #expect(store.lastError == nil)
        #expect(store.task(id: task.id)?.enabled == false)
        #expect(launchd.calls.count == 1)
        #expect(launchd.calls[0].kind == .install(
            enabled: false,
            label: task.label,
            suppressRunAtLoad: false,
            networkProbeHost: "1.1.1.1"
        ))
        #expect(!launchd.loadedLabels.contains(task.label))
        #expect(launchd.disabledLabels.contains(task.label))
        #expect(!launchd.calls.contains(where: {
            if case .install(true, _, _, _) = $0.kind { return true }
            return false
        }))
    }

    @Test("Enabling a disabled task bootstraps it again")
    func enableReloadsDisabledTask() async throws {
        let launchd = MockLaunchdClient()
        let store = makeStore(launchd: launchd)
        let task = sampleTask(enabled: false)
        await store.upsert(task)
        #expect(!launchd.loadedLabels.contains(task.label))
        #expect(launchd.disabledLabels.contains(task.label))

        launchd.clearCalls()
        await store.setEnabled(true, for: task)

        #expect(store.task(id: task.id)?.enabled == true)
        #expect(launchd.calls == [.init(kind: .install(
            enabled: true,
            label: task.label,
            suppressRunAtLoad: false,
            networkProbeHost: "1.1.1.1"
        ))])
        #expect(launchd.loadedLabels.contains(task.label))
        #expect(!launchd.disabledLabels.contains(task.label))
    }

    @Test("Failed disable rolls back in-memory enabled flag")
    func disableFailureRollsBack() async throws {
        let launchd = MockLaunchdClient()
        let store = makeStore(launchd: launchd)
        let task = sampleTask(enabled: true)
        await store.upsert(task)

        launchd.installError = LaunchdError.commandFailed("boom")
        await store.setEnabled(false, for: task)

        #expect(store.lastError != nil)
        #expect(store.task(id: task.id)?.enabled == true)
    }

    @Test("Run Now is rejected for disabled tasks")
    func runNowRejectedWhenDisabled() async throws {
        let launchd = MockLaunchdClient()
        let store = makeStore(launchd: launchd)
        let task = sampleTask(enabled: false)
        await store.upsert(task)
        launchd.clearCalls()

        await store.runNow(task)

        #expect(store.lastError != nil)
        #expect(launchd.calls.isEmpty)
    }

    @Test("Changing domain uninstalls old label then installs new one")
    func domainChangeUninstallsOldLabel() async throws {
        let launchd = MockLaunchdClient()
        let store = makeStore(launchd: launchd)
        var task = sampleTask(enabled: true)
        await store.upsert(task)
        let oldLabel = task.label

        task.labelDomain = "org.example.other"
        launchd.clearCalls()
        await store.upsert(task)

        #expect(launchd.calls.map(\.kind) == [
            .uninstall(label: oldLabel),
            .install(
                enabled: true,
                label: task.label,
                suppressRunAtLoad: false,
                networkProbeHost: "1.1.1.1"
            ),
        ])
        #expect(store.task(id: task.id)?.label == task.label)
        #expect(store.task(id: task.id)?.label != oldLabel)
    }

    @Test("Run Now suppresses RunAtLoad then kickstarts")
    func runNowSuppressesRunAtLoad() async throws {
        let launchd = MockLaunchdClient()
        let store = makeStore(launchd: launchd)
        let task = sampleTask(enabled: true)
        await store.upsert(task)
        launchd.clearCalls()

        await store.runNow(task)

        #expect(store.lastError == nil)
        #expect(launchd.calls.map(\.kind) == [
            .install(
                enabled: true,
                label: task.label,
                suppressRunAtLoad: true,
                networkProbeHost: "1.1.1.1"
            ),
            .kickstart(label: task.label),
        ])
    }

    @Test("Failed upsert does not insert the task")
    func upsertFailureDoesNotInsert() async throws {
        let launchd = MockLaunchdClient()
        let store = makeStore(launchd: launchd)
        launchd.installError = LaunchdError.commandFailed("boom")
        let task = sampleTask(enabled: true)

        let ok = await store.upsert(task)

        #expect(!ok)
        #expect(store.lastError != nil)
        #expect(store.tasks.isEmpty)
    }

    @Test("Reconcile reloads an enabled task that was unloaded externally")
    func reconcileRepairsEnabledButUnloaded() async throws {
        let launchd = MockLaunchdClient()
        let store = makeStore(launchd: launchd)
        let task = sampleTask(enabled: true)
        await store.upsert(task)
        launchd.simulateExternalUnload(label: task.label)
        #expect(!launchd.isLoaded(label: task.label))

        launchd.clearCalls()
        let remaining = await store.reconcileLaunchdState(autoRepair: true)

        #expect(remaining == 0)
        #expect(launchd.isLoaded(label: task.label))
        #expect(store.launchdMismatches.isEmpty)
        #expect(launchd.calls.contains(where: {
            if case .install(true, task.label, false, _) = $0.kind { return true }
            return false
        }))
    }

    @Test("Reconcile unloads a disabled task that is still loaded")
    func reconcileRepairsDisabledButLoaded() async throws {
        let launchd = MockLaunchdClient()
        let store = makeStore(launchd: launchd)
        let task = sampleTask(enabled: false)
        await store.upsert(task)
        launchd.simulateExternalLoad(label: task.label)
        #expect(launchd.isLoaded(label: task.label))

        let remaining = await store.reconcileLaunchdState(autoRepair: true)

        #expect(remaining == 0)
        #expect(!launchd.isLoaded(label: task.label))
    }

    @Test("Enabled once trigger in the past is rejected")
    func onceInPastRejected() async throws {
        let launchd = MockLaunchdClient()
        let store = makeStore(launchd: launchd)
        var trigger = TaskTrigger(kind: .once, startDate: Date().addingTimeInterval(-3600))
        let task = ScheduledTask(
            name: "Past",
            enabled: true,
            labelDomain: "com.example.jobs",
            trigger: trigger,
            action: TaskAction(executablePath: "/bin/echo")
        )

        let ok = await store.upsert(task)

        #expect(!ok)
        #expect(store.tasks.isEmpty)
        #expect(launchd.calls.isEmpty)
        _ = trigger
    }
}
