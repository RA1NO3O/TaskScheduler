import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
final class TaskStore {
    private(set) var tasks: [ScheduledTask] = []
    var lastError: String?

    private let launchd = LaunchdService()
    private let historyStore = HistoryStore()
    private let preferences: AppPreferences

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

    init(preferences: AppPreferences) {
        self.preferences = preferences
        load()
        historyStore.purgeOlderThan(days: preferences.data.logRetentionDays)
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

    func upsert(_ task: ScheduledTask) {
        lastError = nil
        var task = task
        task.modifiedAt = Date()
        do {
            try launchd.install(task)
            if let index = tasks.firstIndex(where: { $0.id == task.id }) {
                tasks[index] = task
            } else {
                tasks.append(task)
            }
            try persist()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func delete(_ task: ScheduledTask) {
        lastError = nil
        do {
            try launchd.uninstall(label: task.label)
            tasks.removeAll { $0.id == task.id }
            historyStore.deleteHistory(for: task.id)
            try? FileManager.default.removeItem(at: AppPaths.runnerURL(for: task.id))
            try persist()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func setEnabled(_ enabled: Bool, for task: ScheduledTask) {
        lastError = nil
        guard var existing = tasks.first(where: { $0.id == task.id }) else { return }
        do {
            try launchd.setEnabled(enabled, label: existing.label)
            existing.enabled = enabled
            existing.modifiedAt = Date()
            // Re-install so plist RunAtLoad / state stay consistent.
            try launchd.install(existing)
            if let index = tasks.firstIndex(where: { $0.id == existing.id }) {
                tasks[index] = existing
            }
            try persist()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func runNow(_ task: ScheduledTask) {
        lastError = nil
        do {
            if !task.settings.allowDemandStart {
                lastError = L10n.string("error.demand_start_disabled")
                return
            }
            // Ensure installed before kickstart.
            try launchd.install(task)
            try launchd.kickstart(label: task.label)
        } catch {
            lastError = error.localizedDescription
        }
    }

    func reloadHistoryCleanup() {
        historyStore.purgeOlderThan(days: preferences.data.logRetentionDays)
    }

    private func load() {
        guard let data = try? Data(contentsOf: AppPaths.tasksIndexURL),
              let decoded = try? decoder.decode([ScheduledTask].self, from: data) else {
            tasks = []
            return
        }
        tasks = decoded
    }

    private func persist() throws {
        let data = try encoder.encode(tasks)
        try data.write(to: AppPaths.tasksIndexURL, options: .atomic)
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
