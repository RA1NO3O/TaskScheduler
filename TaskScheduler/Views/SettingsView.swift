import SwiftUI

struct SettingsView: View {
    @Environment(AppPreferences.self) private var preferences
    @Environment(TaskStore.self) private var store
    @State private var confirmPurge = false

    private var domainIsValid: Bool {
        LabelDomain.isValid(preferences.data.defaultLabelDomain)
    }

    private var probeHostIsValid: Bool {
        TaskValidation.sanitizeNetworkProbeHost(preferences.data.networkProbeHost) != nil
    }

    var body: some View {
        @Bindable var preferences = preferences
        Form {
            Section {
                TextField(L10n.string("field.default_executable"), text: $preferences.data.defaultExecutablePath)
                TextField(L10n.string("field.default_label_domain"), text: $preferences.data.defaultLabelDomain)
                    .font(.system(.body, design: .monospaced))
                    .onSubmit {
                        preferences.data.defaultLabelDomain = LabelDomain.normalize(preferences.data.defaultLabelDomain)
                    }
                if !domainIsValid {
                    Text(L10n.string("error.invalid_label_domain", preferences.data.defaultLabelDomain))
                        .foregroundStyle(.red)
                        .font(.caption)
                }
                TextField(L10n.string("field.network_probe_host"), text: $preferences.data.networkProbeHost)
                    .font(.system(.body, design: .monospaced))
                    .onSubmit {
                        if let sanitized = TaskValidation.sanitizeNetworkProbeHost(preferences.data.networkProbeHost) {
                            preferences.data.networkProbeHost = sanitized
                        }
                    }
                if !probeHostIsValid {
                    Text(L10n.string("error.invalid_network_probe", preferences.data.networkProbeHost))
                        .foregroundStyle(.red)
                        .font(.caption)
                }
            } header: {
                Text(L10n.string("section.defaults"))
            } footer: {
                Text(L10n.string("help.settings.defaults"))
            }

            Section {
                Stepper(value: $preferences.data.logRetentionDays, in: 1...365) {
                    Text(L10n.string("settings.history_retention_format", preferences.data.logRetentionDays))
                }
                Button(L10n.string("settings.purge_history"), role: .destructive) {
                    confirmPurge = true
                }
            } header: {
                Text(L10n.string("detail.history"))
            } footer: {
                Text(L10n.string("help.settings.history"))
            }

            Section {
                LabeledContent(L10n.string("field.app"), value: L10n.string("app.name"))
                LabeledContent(L10n.string("field.backend"), value: L10n.string("settings.backend_value"))
                LabeledContent(L10n.string("field.data_directory")) {
                    Text(AppPaths.applicationSupport.path)
                        .textSelection(.enabled)
                        .font(.system(.caption, design: .monospaced))
                }
                LabeledContent(L10n.string("field.launch_agents_directory")) {
                    Text(AppPaths.launchAgentsDirectory.path)
                        .textSelection(.enabled)
                        .font(.system(.caption, design: .monospaced))
                }
                Button(L10n.string("menu.reveal_launch_agents")) {
                    FinderReveal.launchAgentsFolder()
                }
            } header: {
                Text(L10n.string("section.about"))
            }
        }
        .formStyle(.grouped)
        .frame(width: 520, height: 480)
        .padding()
        .confirmationDialog(
            L10n.string("confirm.purge.title"),
            isPresented: $confirmPurge,
            titleVisibility: .visible
        ) {
            Button(L10n.string("confirm.purge.action"), role: .destructive) {
                store.reloadHistoryCleanup()
            }
            Button(L10n.string("common.cancel"), role: .cancel) {}
        } message: {
            Text(L10n.string("confirm.purge.message"))
        }
    }
}
