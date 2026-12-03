import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
final class TaskStore {
    private(set) var tasks: [ScheduledTask] = []
    var lastError: String?
    /// True while a launchd / disk mutation is in flight off the main actor.
    private(set) var isBusy = false
    /// Task IDs whose enabled flag still disagrees with launchd after repair attempts.
    private(set) var launchdMismatches: [UUID] = []

    private let launchd: any LaunchdClient
    private let historyStore: HistoryStore
    private let preferences: AppPreferences
    private let indexURL: URL
    private let persistEnabled: Bool

    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    init(
        preferences: AppPreferences,
        launchd: any LaunchdClient = LaunchdService(),
        historyStore: HistoryStore = HistoryStore(),
        indexURL: URL? = nil,
        persistEnabled: Bool = true
    ) {
        self.preferences = preferences
        self.launchd = launchd
        self.historyStore = historyStore
        self.indexURL = indexURL ?? AppPaths.tasksIndexURL
        self.persistEnabled = persistEnabled
        load()
        if persistEnabled {
            historyStore.purgeOlderThan(days: preferences.data.logRetentionDays)
            Swift.Task { @MainActor [weak self] in
                await self?.reconcileLaunchdState(autoRepair: true)
            }
        }
    }

    var history: HistoryStore { historyStore }

    func filteredTasks(filter: TaskFilter, search: String) -> [ScheduledTask] {
        tasks
            .filter { filter.matches($0) }
            .filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) || $0.notes.localizedCaseInsensitiveContains(search) }
            .sorted { $0.modifiedAt > $1.modifiedAt }
    }

    func task(id: UUID?) -> ScheduledTask? {
        guard let id else { return nil }
        return tasks.first { $0.id == id }
    }

    @discardableResult
    func upsert(_ task: ScheduledTask) async -> Bool {
        guard !isBusy else { return false }
        lastError = nil
        var task = task
        task.labelDomain = LabelDomain.normalize(task.labelDomain)
        task.modifiedAt = Date()

        do {
            try TaskValidation.validateForInstall(task)
        } catch {
            lastError = error.localizedDescription
            return false
        }

        let previous = tasks.first(where: { $0.id == task.id })
        let probeHost = preferences.resolvedNetworkProbeHost
        let client = launchd
        isBusy = true
        defer { isBusy = false }

        do {
            if task.trigger.kind == .once {
                try? FileManager.default.removeItem(at: AppPaths.onceDoneURL(for: task.id))
            }
            try await runOffMain {
                if let existing = previous, existing.label != task.label {
                    try client.uninstall(label: existing.label)
                }
                do {
                    try client.install(task, suppressRunAtLoad: false, networkProbeHost: probeHost)
                } catch {
                    if let previous {
                        try? client.install(previous, suppressRunAtLoad: false, networkProbeHost: probeHost)
                    }
                    throw error
                }
            }
            if let index = tasks.firstIndex(where: { $0.id == task.id }) {
                tasks[index] = task
            } else {
                tasks.append(task)
            }
            launchdMismatches.removeAll { $0 == task.id }
            try persist()
            return true
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    @discardableResult
    func delete(_ task: ScheduledTask) async -> Bool {
        guard !isBusy else { return false }
        lastError = nil
        let client = launchd
        isBusy = true
        defer { isBusy = false }
        do {
            try await runOffMain {
                try client.uninstall(label: task.label)
            }
            tasks.removeAll { $0.id == task.id }
            launchdMismatches.removeAll { $0 == task.id }
            historyStore.deleteHistory(for: task.id)
            let fm = FileManager.default
            try? fm.removeItem(at: AppPaths.runnerURL(for: task.id))
            try? fm.removeItem(at: AppPaths.onceDoneURL(for: task.id))
            try? fm.removeItem(at: AppPaths.launchdStdoutURL(for: task.id))
            try? fm.removeItem(at: AppPaths.launchdStderrURL(for: task.id))
            if let logs = try? fm.contentsOfDirectory(at: AppPaths.logsDirectory, includingPropertiesForKeys: nil) {
                let prefix = task.id.uuidString.lowercased() + "_"
                for file in logs where file.lastPathComponent.hasPrefix(prefix) {
                    try? fm.removeItem(at: file)
                }
            }
            try persist()
            return true
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    /// Updates enabled state through a single install path.
    @discardableResult
    func setEnabled(_ enabled: Bool, for task: ScheduledTask) async -> Bool {
        guard !isBusy else { return false }
        lastError = nil
        guard var existing = tasks.first(where: { $0.id == task.id }) else { return false }
        let previous = existing
        existing.enabled = enabled
        existing.modifiedAt = Date()

        do {
            try TaskValidation.validateForInstall(existing)
        } catch {
            lastError = error.localizedDescription
            return false
        }

        let probeHost = preferences.resolvedNetworkProbeHost
        let client = launchd
        isBusy = true
        defer { isBusy = false }
        do {
            try await runOffMain {
                do {
                    try client.install(existing, suppressRunAtLoad: false, networkProbeHost: probeHost)
                } catch {
                    try? client.install(previous, suppressRunAtLoad: false, networkProbeHost: probeHost)
                    throw error
                }
            }
            if let index = tasks.firstIndex(where: { $0.id == existing.id }) {
                tasks[index] = existing
            }
            launchdMismatches.removeAll { $0 == existing.id }
            try persist()
            return true
        } catch {
            if let index = tasks.firstIndex(where: { $0.id == previous.id }) {
                tasks[index] = previous
            }
            lastError = error.localizedDescription
            return false
        }
    }

    func runNow(_ task: ScheduledTask) async {
        guard !isBusy else { return }
        lastError = nil
        if !task.settings.allowDemandStart {
            lastError = L10n.string("error.demand_start_disabled")
            return
        }
        guard task.enabled else {
            lastError = L10n.string("error.disabled_cannot_run")
            return
        }

        do {
            try TaskValidation.validateExecutable(task.action.executablePath)
            try TaskValidation.validateWorkingDirectory(task.action.workingDirectory)
        } catch {
            lastError = error.localizedDescription
            return
        }

        let probeHost = preferences.resolvedNetworkProbeHost
        let client = launchd
        isBusy = true
        defer { isBusy = false }
        do {
            if task.trigger.kind == .once {
                try? FileManager.default.removeItem(at: AppPaths.onceDoneURL(for: task.id))
            }
            try await runOffMain {
                // Suppress RunAtLoad so at-login tasks are not started by bootstrap
                // and then immediately killed/restarted by kickstart -k.
                try client.install(task, suppressRunAtLoad: true, networkProbeHost: probeHost)
                try client.kickstart(label: task.label)
            }
            historyStore.noteExternalChange()
            scheduleHistoryRefreshNudges()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func reloadHistoryCleanup() {
        historyStore.purgeOlderThan(days: preferences.data.logRetentionDays)
    }

    /// Compare each task's enabled flag with launchd load state and optionally repair.
    @discardableResult
    func reconcileLaunchdState(autoRepair: Bool = true) async -> Int {
        guard !isBusy else { return launchdMismatches.count }
        let snapshot = tasks
        let probeHost = preferences.resolvedNetworkProbeHost
        let client = launchd
        isBusy = true
        defer { isBusy = false }

        let remaining: [UUID] = await Swift.Task.detached(priority: .userInitiated) {
            var leftover: [UUID] = []
            for task in snapshot {
                let loaded = client.isLoaded(label: task.label)
                let mismatch = (task.enabled && !loaded) || (!task.enabled && loaded)
                guard mismatch else { continue }
                if autoRepair {
                    do {
                        try client.install(task, suppressRunAtLoad: false, networkProbeHost: probeHost)
                        let stillLoaded = client.isLoaded(label: task.label)
                        let stillMismatched = (task.enabled && !stillLoaded) || (!task.enabled && stillLoaded)
                        if stillMismatched {
                            leftover.append(task.id)
                        }
                    } catch {
                        leftover.append(task.id)
                    }
                } else {
                    leftover.append(task.id)
                }
            }
            return leftover
        }.value

        launchdMismatches = remaining
        if !remaining.isEmpty {
            lastError = L10n.string("error.launchd_mismatch", remaining.count)
        }
        return remaining.count
    }

    private func runOffMain(_ work: @escaping @Sendable () throws -> Void) async throws {
        try await Swift.Task.detached(priority: .userInitiated) {
            try work()
        }.value
    }

    private func scheduleHistoryRefreshNudges() {
        let delays: [TimeInterval] = [0.8, 2.0, 5.0]
        for delay in delays {
            Swift.Task { @MainActor in
                try? await Swift.Task.sleep(for: .seconds(delay))
                historyStore.noteExternalChange()
            }
        }
    }

    private func load() {
        guard persistEnabled else { return }
        let fm = FileManager.default
        guard fm.fileExists(atPath: indexURL.path) else {
            tasks = []
            return
        }
        do {
            let data = try Data(contentsOf: indexURL)
            tasks = try decoder.decode([ScheduledTask].self, from: data)
        } catch {
            // Move the corrupt index aside instead of overwriting it on the next save.
            let backupURL = indexURL.appendingPathExtension("corrupt")
            try? fm.removeItem(at: backupURL)
            try? fm.moveItem(at: indexURL, to: backupURL)
            tasks = []
            lastError = L10n.string("error.tasks_index_corrupt")
        }
    }

    private func persist() throws {
        guard persistEnabled else { return }
        let data = try encoder.encode(tasks)
        try data.write(to: indexURL, options: .atomic)
    }
}

enum TaskFilter: String, CaseIterable, Identifiable {
    case all
    case enabled
    case disabled

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return L10n.string("filter.all")
        case .enabled: return L10n.string("filter.enabled")
        case .disabled: return L10n.string("filter.disabled")
        }
    }

    var systemImage: String {
        switch self {
        case .all: return "list.bullet"
        case .enabled: return "checkmark.circle"
        case .disabled: return "pause.circle"
        }
    }

    func matches(_ task: ScheduledTask) -> Bool {
        switch self {
        case .all: return true
        case .enabled: return task.enabled
        case .disabled: return !task.enabled
        }
    }
}
