import AppKit
import SwiftUI

struct TaskEditorView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var draft: ScheduledTask
    var onSave: (ScheduledTask) -> Void

    @State private var environmentText: String = ""
    @State private var selectedWeekdays: Set<Int> = []

    init(task: ScheduledTask, onSave: @escaping (ScheduledTask) -> Void) {
        _draft = State(initialValue: task)
        self.onSave = onSave
        _environmentText = State(initialValue: Self.encodeEnvironment(task.action.environment))
        _selectedWeekdays = State(initialValue: Set(task.trigger.weekdays))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("常规") {
                    TextField("名称", text: $draft.name)
                    Toggle("启用", isOn: $draft.enabled)
                    TextField("备注", text: $draft.notes, axis: .vertical)
                        .lineLimit(2...4)
                }

                Section("触发器") {
                    Picker("类型", selection: $draft.trigger.kind) {
                        ForEach(TriggerKind.allCases) { kind in
                            Text(kind.title).tag(kind)
                        }
                    }
                    .pickerStyle(.menu)

                    switch draft.trigger.kind {
                    case .once:
                        DatePicker("运行时间", selection: $draft.trigger.startDate)
                    case .daily:
                        DatePicker("每天于", selection: $draft.trigger.startDate, displayedComponents: .hourAndMinute)
                    case .weekly:
                        DatePicker("时间", selection: $draft.trigger.startDate, displayedComponents: .hourAndMinute)
                        weekdayPicker
                    case .monthly:
                        DatePicker("时间", selection: $draft.trigger.startDate, displayedComponents: .hourAndMinute)
                        Stepper(value: $draft.trigger.dayOfMonth, in: 1...31) {
                            Text("每月 \(draft.trigger.dayOfMonth) 日")
                        }
                    case .interval:
                        Stepper(value: $draft.trigger.intervalSeconds, in: 10...86400, step: 10) {
                            Text("间隔 \(draft.trigger.intervalSeconds) 秒")
                        }
                    case .atLogin:
                        Text("用户登录（或 LaunchAgent 加载）时运行一次。")
                            .foregroundStyle(.secondary)
                    }
                }

                Section("操作") {
                    HStack {
                        TextField("可执行文件", text: $draft.action.executablePath)
                        Button("选择…") { pickExecutable() }
                    }
                    TextField("参数（每行一个）", text: $draft.action.arguments, axis: .vertical)
                        .lineLimit(2...6)
                        .font(.system(.body, design: .monospaced))
                    HStack {
                        TextField("工作目录（可选）", text: $draft.action.workingDirectory)
                        Button("选择…") { pickDirectory() }
                    }
                    TextField("环境变量 KEY=VALUE（每行一个）", text: $environmentText, axis: .vertical)
                        .lineLimit(2...6)
                        .font(.system(.body, design: .monospaced))
                }

                Section("条件") {
                    Toggle("仅在接通电源时运行", isOn: $draft.conditions.requireACPower)
                    Toggle("仅在网络可用时运行", isOn: $draft.conditions.requireNetwork)
                }

                Section("设置") {
                    Toggle("允许按需运行", isOn: $draft.settings.allowDemandStart)
                    Toggle("失败时保持重试", isOn: $draft.settings.restartOnFailure)
                    if draft.settings.restartOnFailure {
                        Stepper(value: $draft.settings.maxRestarts, in: 1...20) {
                            Text("最多重试 \(draft.settings.maxRestarts) 次")
                        }
                    }
                    Stepper(value: $draft.settings.timeoutSeconds, in: 0...86400, step: 30) {
                        Text(draft.settings.timeoutSeconds == 0 ? "无超时" : "超时 \(draft.settings.timeoutSeconds) 秒")
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(draft.createdAt == draft.modifiedAt && draft.name == "新建任务" ? "新建任务" : "编辑任务")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("存储") { save() }
                        .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                  || draft.action.executablePath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .frame(minWidth: 560, minHeight: 520)
        }
    }

    private var weekdayPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("星期")
            HStack {
                ForEach(1...7, id: \.self) { day in
                    let title = Calendar.current.veryShortWeekdaySymbols[day - 1]
                    Toggle(title, isOn: Binding(
                        get: { selectedWeekdays.contains(day) },
                        set: { isOn in
                            if isOn {
                                selectedWeekdays.insert(day)
                            } else {
                                selectedWeekdays.remove(day)
                            }
                        }
                    ))
                    .toggleStyle(.button)
                }
            }
        }
    }

    private func save() {
        draft.action.environment = Self.decodeEnvironment(environmentText)
        if draft.trigger.kind == .weekly {
            draft.trigger.weekdays = selectedWeekdays.sorted()
            if draft.trigger.weekdays.isEmpty {
                draft.trigger.weekdays = [Calendar.current.component(.weekday, from: Date())]
            }
        }
        draft.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        onSave(draft)
        dismiss()
    }

    private func pickExecutable() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            draft.action.executablePath = url.path
        }
    }

    private func pickDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            draft.action.workingDirectory = url.path
        }
    }

    private static func encodeEnvironment(_ env: [String: String]) -> String {
        env.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: "\n")
    }

    private static func decodeEnvironment(_ text: String) -> [String: String] {
        var result: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard let idx = trimmed.firstIndex(of: "=") else { continue }
            let key = String(trimmed[..<idx]).trimmingCharacters(in: .whitespaces)
            let value = String(trimmed[trimmed.index(after: idx)...])
            guard !key.isEmpty else { continue }
            result[key] = value
        }
        return result
    }
}
