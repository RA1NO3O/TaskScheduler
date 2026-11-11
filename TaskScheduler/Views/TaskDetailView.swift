import SwiftUI

struct TaskDetailView: View {
    let task: ScheduledTask
    var onEdit: () -> Void

    @Environment(TaskStore.self) private var store
    @State private var pane: DetailPane = .overview

    private enum DetailPane: String, CaseIterable, Identifiable {
        case overview
        case history

        var id: String { rawValue }

        var title: String {
            switch self {
            case .overview: return L10n.string("detail.overview")
            case .history: return L10n.string("detail.history")
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker(L10n.string("detail.pane"), selection: $pane) {
                ForEach(DetailPane.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .padding()

            Divider()

            switch pane {
            case .overview:
                overview
            case .history:
                HistoryListView(taskID: task.id)
            }
        }
        .navigationTitle(task.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(L10n.string("common.edit"), action: onEdit)
                    .keyboardShortcut("e", modifiers: .command)
            }
            ToolbarItem(placement: .automatic) {
                Button {
                    store.runNow(task)
                } label: {
                    Label(L10n.string("toolbar.run_now"), systemImage: "play.fill")
                }
            }
        }
    }

    private var overview: some View {
        Form {
            Section(L10n.string("section.general")) {
                LabeledContent(L10n.string("field.name"), value: task.name)
                LabeledContent(L10n.string("field.status"), value: L10n.enabledLabel(task.enabled))
                LabeledContent(L10n.string("field.label")) {
                    Text(task.label)
                        .textSelection(.enabled)
                        .font(.system(.body, design: .monospaced))
                }
                if !task.notes.isEmpty {
                    LabeledContent(L10n.string("field.notes"), value: task.notes)
                }
            }

            Section(L10n.string("section.trigger")) {
                LabeledContent(L10n.string("field.type"), value: task.trigger.kind.title)
                LabeledContent(L10n.string("field.summary"), value: task.trigger.summary)
            }

            Section(L10n.string("section.action")) {
                LabeledContent(L10n.string("field.program")) {
                    Text(task.action.executablePath)
                        .textSelection(.enabled)
                        .font(.system(.body, design: .monospaced))
                }
                if !task.action.arguments.isEmpty {
                    LabeledContent(L10n.string("field.arguments"), value: task.action.arguments)
                }
                if !task.action.workingDirectory.isEmpty {
                    LabeledContent(L10n.string("field.working_directory"), value: task.action.workingDirectory)
                }
            }

            Section(L10n.string("section.conditions_settings")) {
                LabeledContent(L10n.string("field.require_ac"), value: L10n.yesNo(task.conditions.requireACPower))
                LabeledContent(L10n.string("field.require_network"), value: L10n.yesNo(task.conditions.requireNetwork))
                LabeledContent(
                    L10n.string("field.timeout"),
                    value: task.settings.timeoutSeconds > 0
                        ? L10n.string("editor.timeout_seconds_format", task.settings.timeoutSeconds)
                        : L10n.string("editor.timeout_none")
                )
                LabeledContent(
                    L10n.string("field.restart_on_failure"),
                    value: task.settings.restartOnFailure
                        ? L10n.string("editor.restart_yes_format", task.settings.maxRestarts)
                        : L10n.yesNo(false)
                )
                LabeledContent(L10n.string("field.allow_demand"), value: L10n.yesNo(task.settings.allowDemandStart))
            }

            Section(L10n.string("section.time")) {
                LabeledContent(
                    L10n.string("field.created_at"),
                    value: task.createdAt.formatted(date: .abbreviated, time: .shortened)
                )
                LabeledContent(
                    L10n.string("field.modified_at"),
                    value: task.modifiedAt.formatted(date: .abbreviated, time: .shortened)
                )
            }
        }
        .formStyle(.grouped)
    }
}
