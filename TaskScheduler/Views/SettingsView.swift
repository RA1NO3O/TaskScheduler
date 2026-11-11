import SwiftUI

struct SettingsView: View {
    @Environment(AppPreferences.self) private var preferences
    @Environment(TaskStore.self) private var store

    var body: some View {
        @Bindable var preferences = preferences
        Form {
            Section("默认值") {
                TextField("默认可执行文件", text: $preferences.data.defaultExecutablePath)
            }

            Section("历史") {
                Stepper(value: $preferences.data.logRetentionDays, in: 1...365) {
                    Text("保留 \(preferences.data.logRetentionDays) 天")
                }
                Button("立即清理过期历史") {
                    store.reloadHistoryCleanup()
                }
            }

            Section("关于") {
                LabeledContent("应用", value: "Task Scheduler")
                LabeledContent("调度后端", value: "launchd (LaunchAgents)")
                LabeledContent("数据目录") {
                    Text(AppPaths.applicationSupport.path)
                        .textSelection(.enabled)
                        .font(.system(.caption, design: .monospaced))
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 320)
        .padding()
    }
}
