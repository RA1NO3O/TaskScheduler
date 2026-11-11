import SwiftUI

struct HistoryListView: View {
    let taskID: UUID
    @Environment(TaskStore.self) private var store
    @State private var tick = Date()

    private let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    private var records: [RunRecord] {
        _ = tick
        return store.history.records(for: taskID)
    }

    var body: some View {
        Group {
            if records.isEmpty {
                ContentUnavailableView(
                    L10n.string("empty.no_history.title"),
                    systemImage: "clock",
                    description: Text(L10n.string("empty.no_history.body"))
                )
            } else {
                List(records) { record in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(record.statusText)
                                .font(.headline)
                            Spacer()
                            Text(record.startedAt.formatted(date: .abbreviated, time: .standard))
                                .foregroundStyle(.secondary)
                                .font(.caption)
                        }
                        if let ended = record.endedAt {
                            Text(L10n.string("history.ended_format", ended.formatted(date: .omitted, time: .standard)))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if let stdout = record.stdoutPath {
                            Text("stdout: \(stdout)")
                                .font(.system(.caption2, design: .monospaced))
                                .textSelection(.enabled)
                                .foregroundStyle(.secondary)
                        }
                        if let stderr = record.stderrPath {
                            Text("stderr: \(stderr)")
                                .font(.system(.caption2, design: .monospaced))
                                .textSelection(.enabled)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .onReceive(timer) { value in
            tick = value
        }
    }
}
