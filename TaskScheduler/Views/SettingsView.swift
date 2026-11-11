import SwiftUI

struct SettingsView: View {
    @Environment(AppPreferences.self) private var preferences
    @Environment(TaskStore.self) private var store

    var body: some View {
        @Bindable var preferences = preferences
        Form {
            Section(L10n.string("section.defaults")) {
                TextField(L10n.string("field.default_executable"), text: $preferences.data.defaultExecutablePath)
            }

            Section(L10n.string("detail.history")) {
                Stepper(value: $preferences.data.logRetentionDays, in: 1...365) {
                    Text(L10n.string("settings.history_retention_format", preferences.data.logRetentionDays))
                }
                Button(L10n.string("settings.purge_history")) {
                    store.reloadHistoryCleanup()
                }
            }

            Section(L10n.string("section.about")) {
                LabeledContent(L10n.string("field.app"), value: L10n.string("app.name"))
                LabeledContent(L10n.string("field.backend"), value: L10n.string("settings.backend_value"))
                LabeledContent(L10n.string("field.data_directory")) {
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
