import AppKit
import SwiftUI

struct TaskEditorView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var draft: ScheduledTask
    /// Returns `true` when the store accepted the save; the editor dismisses only then.
    var onSave: (ScheduledTask) async -> Bool

    @State private var environmentText: String = ""
    @State private var selectedWeekdays: Set<Int> = []
    @State private var isSaving = false

    init(task: ScheduledTask, onSave: @escaping (ScheduledTask) async -> Bool) {
        _draft = State(initialValue: task)
        self.onSave = onSave
        _environmentText = State(initialValue: Self.encodeEnvironment(task.action.environment))
        _selectedWeekdays = State(initialValue: Set(task.trigger.weekdays))
    }

    private var isNewTask: Bool {
        draft.createdAt == draft.modifiedAt && draft.name == L10n.newTaskName
    }

    private var domainIsValid: Bool {
        LabelDomain.isValid(draft.labelDomain)
    }

    private var onceScheduleIsPast: Bool {
        guard draft.trigger.kind == .once else { return false }
        do {
            try TaskValidation.validateOnceSchedule(draft.trigger, enabled: true)
            return false
        } catch {
            return true
        }
    }

    private var previewLabel: String {
        LabelDomain.makeLabel(domain: draft.labelDomain, taskID: draft.id)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(L10n.string("field.name"), text: $draft.name)
                    Toggle(L10n.string("field.enabled"), isOn: $draft.enabled)
                    TextField(L10n.string("field.notes"), text: $draft.notes, axis: .vertical)
                        .lineLimit(2...4)
                } header: {
                    Text(L10n.string("section.general"))
                } footer: {
                    Text(L10n.string("help.editor.general"))
                }

                Section {
                    TextField(L10n.string("field.label_domain"), text: $draft.labelDomain)
                        .font(.system(.body, design: .monospaced))
                        .textFieldStyle(.roundedBorder)
                    LabeledContent(L10n.string("field.label_preview")) {
                        Text(previewLabel)
                            .textSelection(.enabled)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(domainIsValid ? Color.secondary : Color.red)
                    }
                } header: {
                    Text(L10n.string("section.label_domain"))
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.string("help.editor.label_domain"))
                        helpLinkRow
                    }
                }

                Section {
                    Picker(L10n.string("field.type"), selection: $draft.trigger.kind) {
                        ForEach(TriggerKind.allCases) { kind in
                            Text(kind.title).tag(kind)
                        }
                    }
                    .pickerStyle(.menu)

                    switch draft.trigger.kind {
                    case .once:
                        DatePicker(L10n.string("editor.run_at"), selection: $draft.trigger.startDate)
                    case .daily:
                        DatePicker(
                            L10n.string("editor.daily_at"),
                            selection: $draft.trigger.startDate,
                            displayedComponents: .hourAndMinute
                        )
                    case .weekly:
                        DatePicker(
                            L10n.string("editor.time"),
                            selection: $draft.trigger.startDate,
                            displayedComponents: .hourAndMinute
                        )
                        weekdayPicker
                    case .monthly:
                        DatePicker(
                            L10n.string("editor.time"),
                            selection: $draft.trigger.startDate,
                            displayedComponents: .hourAndMinute
                        )
                        Stepper(value: $draft.trigger.dayOfMonth, in: 1...31) {
                            Text(L10n.string("editor.day_of_month_format", draft.trigger.dayOfMonth))
                        }
                    case .interval:
                        Stepper(value: $draft.trigger.intervalSeconds, in: 10...86400, step: 10) {
                            Text(L10n.string("editor.interval_format", draft.trigger.intervalSeconds))
                        }
                    case .atLogin:
                        Text(L10n.string("editor.at_login_help"))
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text(L10n.string("section.trigger"))
                } footer: {
                    Text(L10n.string("help.editor.trigger"))
                }

                Section {
                    HStack {
                        TextField(L10n.string("field.executable"), text: $draft.action.executablePath)
                        Button(L10n.string("common.choose")) { pickExecutable() }
                    }
                    TextField(L10n.string("field.arguments_hint"), text: $draft.action.arguments, axis: .vertical)
                        .lineLimit(2...6)
                        .font(.system(.body, design: .monospaced))
                    HStack {
                        TextField(
                            L10n.string("field.working_directory_optional"),
                            text: $draft.action.workingDirectory
                        )
                        Button(L10n.string("common.choose")) { pickDirectory() }
                    }
                    TextField(
                        L10n.string("field.environment_hint"),
                        text: $environmentText,
                        axis: .vertical
                    )
                    .lineLimit(2...6)
                    .font(.system(.body, design: .monospaced))
                } header: {
                    Text(L10n.string("section.action"))
                } footer: {
                    Text(L10n.string("help.editor.action"))
                }

                Section {
                    Toggle(L10n.string("editor.require_ac_toggle"), isOn: $draft.conditions.requireACPower)
                    Toggle(L10n.string("editor.require_network_toggle"), isOn: $draft.conditions.requireNetwork)
                } header: {
                    Text(L10n.string("section.conditions"))
                } footer: {
                    Text(L10n.string("help.editor.conditions"))
                }

                if onceScheduleIsPast && draft.enabled {
                    Section {
                        Label(L10n.string("error.once_in_past"), systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }

                Section {
                    Toggle(L10n.string("editor.allow_demand_toggle"), isOn: $draft.settings.allowDemandStart)
                    Toggle(L10n.string("editor.restart_toggle"), isOn: $draft.settings.restartOnFailure)
                    if draft.settings.restartOnFailure {
                        Stepper(value: $draft.settings.maxRestarts, in: 1...20) {
                            Text(L10n.string("editor.max_restarts_format", draft.settings.maxRestarts))
                        }
                    }
                    Stepper(value: $draft.settings.timeoutSeconds, in: 0...86400, step: 30) {
                        Text(
                            draft.settings.timeoutSeconds == 0
                                ? L10n.string("editor.no_timeout")
                                : L10n.string("editor.timeout_format", draft.settings.timeoutSeconds)
                        )
                    }
                } header: {
                    Text(L10n.string("section.settings"))
                } footer: {
                    Text(L10n.string("help.editor.settings"))
                }
            }
            .formStyle(.grouped)
            .navigationTitle(isNewTask ? L10n.string("editor.new_title") : L10n.string("editor.edit_title"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.string("common.cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.string("common.save")) {
                        Task { await save() }
                    }
                    .disabled(
                        isSaving
                            || draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || draft.action.executablePath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || !domainIsValid
                            || (onceScheduleIsPast && draft.enabled)
                    )
                }
            }
            .frame(minWidth: 620, minHeight: 600)
        }
    }

    private var helpLinkRow: some View {
        VStack(alignment: .leading, spacing: 5) {
            helpLinkButton(
                title: L10n.string("help.link.user_guide"),
                systemImage: "book"
            ) {
                NotificationCenter.default.post(name: .openUserGuide, object: nil)
            }
            helpLinkButton(
                title: L10n.string("help.link.launchd_plist"),
                systemImage: "doc.text",
                showsExternalIndicator: true
            ) {
                HelpOpener.openLaunchdPlistManPage()
            }
            helpLinkButton(
                title: L10n.string("help.link.launchctl"),
                systemImage: "terminal",
                showsExternalIndicator: true
            ) {
                HelpOpener.openLaunchctlManPage()
            }
            helpLinkButton(
                title: L10n.string("help.link.daemons_agents"),
                systemImage: "safari",
                showsExternalIndicator: true
            ) {
                HelpOpener.openDaemonsAndAgentsDoc()
            }
        }
        .padding(.top, 2)
    }

    private func helpLinkButton(
        title: String,
        systemImage: String,
        showsExternalIndicator: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Image(systemName: systemImage)
                    .imageScale(.small)
                    .frame(width: 12, alignment: .center)
                Text(title)
                if showsExternalIndicator {
                    Image(systemName: "arrow.up.right")
                        .imageScale(.small)
                        .font(.caption2)
                }
            }
            .font(.caption)
            .foregroundStyle(Color(nsColor: .linkColor))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityAddTraits(.isLink)
    }

    private var weekdayPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.string("editor.weekdays"))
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

    private func save() async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        draft.labelDomain = LabelDomain.normalize(draft.labelDomain)
        draft.action.environment = Self.decodeEnvironment(environmentText)
        if draft.trigger.kind == .weekly {
            draft.trigger.weekdays = selectedWeekdays.sorted()
            if draft.trigger.weekdays.isEmpty {
                draft.trigger.weekdays = [Calendar.current.component(.weekday, from: Date())]
            }
        }
        draft.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if await onSave(draft) {
            dismiss()
        }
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
