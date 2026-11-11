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
            case .overview: return "概览"
            case .history: return "历史"
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("面板", selection: $pane) {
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
                Button("编辑", action: onEdit)
                    .keyboardShortcut("e", modifiers: .command)
            }
            ToolbarItem(placement: .automatic) {
                Button {
                    store.runNow(task)
                } label: {
                    Label("立即运行", systemImage: "play.fill")
                }
            }
        }
    }

    private var overview: some View {
        Form {
            Section("常规") {
                LabeledContent("名称", value: task.name)
                LabeledContent("状态", value: task.enabled ? "已启用" : "已禁用")
                LabeledContent("Label") {
                    Text(task.label)
                        .textSelection(.enabled)
                        .font(.system(.body, design: .monospaced))
                }
                if !task.notes.isEmpty {
                    LabeledContent("备注", value: task.notes)
                }
            }

            Section("触发器") {
                LabeledContent("类型", value: task.trigger.kind.title)
                LabeledContent("摘要", value: task.trigger.summary)
            }

            Section("操作") {
                LabeledContent("程序") {
                    Text(task.action.executablePath)
                        .textSelection(.enabled)
                        .font(.system(.body, design: .monospaced))
                }
                if !task.action.arguments.isEmpty {
                    LabeledContent("参数", value: task.action.arguments)
                }
                if !task.action.workingDirectory.isEmpty {
                    LabeledContent("工作目录", value: task.action.workingDirectory)
                }
            }

            Section("条件与设置") {
                LabeledContent("需要接通电源", value: task.conditions.requireACPower ? "是" : "否")
                LabeledContent("需要网络", value: task.conditions.requireNetwork ? "是" : "否")
                LabeledContent("超时", value: task.settings.timeoutSeconds > 0 ? "\(task.settings.timeoutSeconds) 秒" : "无")
                LabeledContent("失败重试", value: task.settings.restartOnFailure ? "是（最多 \(task.settings.maxRestarts) 次）" : "否")
                LabeledContent("允许按需运行", value: task.settings.allowDemandStart ? "是" : "否")
            }

            Section("时间") {
                LabeledContent("创建于", value: task.createdAt.formatted(date: .abbreviated, time: .shortened))
                LabeledContent("修改于", value: task.modifiedAt.formatted(date: .abbreviated, time: .shortened))
            }
        }
        .formStyle(.grouped)
    }
}
