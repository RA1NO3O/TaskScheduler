import Foundation
import Observation

@Observable
final class HistoryStore {
    /// Bumped when history may have changed so SwiftUI can refresh Last Result / lists.
    private(set) var revision: Int = 0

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

    func noteExternalChange() {
        revision += 1
    }

    func records(for taskID: UUID) -> [RunRecord] {
        let url = AppPaths.historyURL(for: taskID)
        guard let data = try? Data(contentsOf: url),
              let records = try? decoder.decode([RunRecord].self, from: data) else {
            return []
        }
        return records.sorted { $0.startedAt > $1.startedAt }
    }

    func latest(for taskID: UUID) -> RunRecord? {
        records(for: taskID).first
    }

    func append(_ record: RunRecord) throws {
        var existing = records(for: record.taskID)
        existing.insert(record, at: 0)
        let url = AppPaths.historyURL(for: record.taskID)
        let data = try encoder.encode(existing)
        try data.write(to: url, options: .atomic)
        noteExternalChange()
    }

    func purgeOlderThan(days: Int) {
        guard days > 0 else { return }
        let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date.distantPast
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: AppPaths.historyDirectory, includingPropertiesForKeys: nil) else {
            return
        }
        var changed = false
        for file in files where file.pathExtension == "json" {
            guard let records = try? decoder.decode([RunRecord].self, from: Data(contentsOf: file)) else { continue }
            let filtered = records.filter { $0.startedAt >= cutoff }
            if filtered.count != records.count {
                if let data = try? encoder.encode(filtered) {
                    try? data.write(to: file, options: .atomic)
                }
                let keptPaths = Set(filtered.compactMap(\.stdoutPath) + filtered.compactMap(\.stderrPath))
                for removed in records where !filtered.contains(removed) {
                    if let stdout = removed.stdoutPath, !keptPaths.contains(stdout) {
                        try? fm.removeItem(atPath: stdout)
                    }
                    if let stderr = removed.stderrPath, !keptPaths.contains(stderr) {
                        try? fm.removeItem(atPath: stderr)
                    }
                }
                changed = true
            }
        }
        if changed {
            noteExternalChange()
        }
    }

    func deleteHistory(for taskID: UUID) {
        try? FileManager.default.removeItem(at: AppPaths.historyURL(for: taskID))
        noteExternalChange()
    }
}
