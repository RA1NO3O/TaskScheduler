import SwiftUI

private enum PendingConfirm: Identifiable {
    case delete(ScheduledTask)
    case disable(ScheduledTask)

    var id: UUID {
        switch self {
        case .delete(let task), .disable(let task):
            return task.id
        }
    }

    var task: ScheduledTask {
        switch self {
        case .delete(let task), .disable(let task):
            return task
        }
    }
}

struct ContentView: View {
    @Environment(TaskStore.self) private var store
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.scenePhase) private var scenePhase
    @State private var filter: TaskFilter = .all
    @State private var search = ""
    @State private var selection: UUID?
    @State private var editingTask: ScheduledTask?
    @State private var isCreating = false
    @State private var pendingConfirm: PendingConfirm?
    @State private var draftTask = ScheduledTask()

    private var filtered: [ScheduledTask] {
        store.filteredTasks(filter: filter, search: search)
    }

    private var selectedTask: ScheduledTask? {
        guard let selection,
              filtered.contains(where: { $0.id == selection }) else {
            return nil
        }
        return store.task(id: selection)
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $filter) {
                Section(L10n.string("sidebar.library")) {
                    ForEach(TaskFilter.allCases) { item in
                        Label(item.title, systemImage: item.systemImage)
                            .tag(item)
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 160, ideal: 180, max: 240)
            .navigationTitle(L10n.string("app.name"))
        } content: {
            taskList
                .navigationSplitViewColumnWidth(min: 280, ideal: 340, max: 480)
        } detail: {
            if let task = selectedTask {
                TaskDetailView(task: task) {
                    editingTask = task
                }
            } else {
                ContentUnavailableView(
                    L10n.string("empty.select_task.title"),
                    systemImage: "calendar.badge.clock",
                    description: Text(L10n.string("empty.select_task.body"))
                )
            }
        }
        .searchable(text: $search, placement: .toolbar, prompt: L10n.string("search.prompt"))
        .toolbar { toolbarContent }
        .onChange(of: filter) { _, _ in
            clampSelectionToFiltered()
        }
        .onChange(of: search) { _, _ in
            clampSelectionToFiltered()
        }
        .onChange(of: store.tasks.map(\.id)) { _, _ in
            clampSelectionToFiltered()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task {
                    await store.reconcileLaunchdState(autoRepair: true)
                    store.history.noteExternalChange()
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .createTask)) { _ in
            presentNewTask()
        }
        .onReceive(NotificationCenter.default.publisher(for: .revealLaunchAgents)) { _ in
            FinderReveal.launchAgentsFolder()
        }
        .onReceive(NotificationCenter.default.publisher(for: .revealSelectedPlist)) { _ in
            if let task = selectedTask {
                FinderReveal.plist(for: task)
            } else {
                FinderReveal.launchAgentsFolder()
            }
        }
        .sheet(isPresented: $isCreating) {
            TaskEditorView(task: draftTask) { saved in
                let ok = await store.upsert(saved)
                if ok {
                    selection = saved.id
                }
                return ok
            }
        }
        .sheet(item: $editingTask) { task in
            TaskEditorView(task: task) { saved in
                let ok = await store.upsert(saved)
                if ok {
                    selection = saved.id
                }
                return ok
            }
        }
        .confirmationDialog(
            confirmTitle,
            isPresented: Binding(
                get: { pendingConfirm != nil },
                set: { if !$0 { pendingConfirm = nil } }
            ),
            titleVisibility: .visible
        ) {
            switch pendingConfirm {
            case .delete:
                Button(L10n.string("confirm.delete.action"), role: .destructive) {
                    if case .delete(let task) = pendingConfirm {
                        Task {
                            let ok = await store.delete(task)
                            if ok, selection == task.id { selection = nil }
                        }
                    }
                    pendingConfirm = nil
                }
            case .disable:
                Button(L10n.string("toolbar.disable"), role: .destructive) {
                    if case .disable(let task) = pendingConfirm {
                        Task { await store.setEnabled(false, for: task) }
                    }
                    pendingConfirm = nil
                }
            case nil:
                EmptyView()
            }
            Button(L10n.string("common.cancel"), role: .cancel) {
                pendingConfirm = nil
            }
        } message: {
            Text(confirmMessage)
        }
        .alert(L10n.string("alert.operation_failed"), isPresented: Binding(
            get: { store.lastError != nil },
            set: { if !$0 { store.lastError = nil } }
        )) {
            Button(L10n.string("common.ok"), role: .cancel) { store.lastError = nil }
        } message: {
            Text(store.lastError ?? "")
        }
        .overlay {
            if store.isBusy {
                ZStack {
                    Color.black.opacity(0.08).ignoresSafeArea()
                    ProgressView()
                        .controlSize(.large)
                        .padding(20)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
                .allowsHitTesting(true)
            }
        }
    }

    private var confirmTitle: String {
        switch pendingConfirm {
        case .delete: return L10n.string("confirm.delete.title")
        case .disable: return L10n.string("confirm.disable.title")
        case nil: return ""
        }
    }

    private var confirmMessage: String {
        switch pendingConfirm {
        case .delete(let task):
            return L10n.string("confirm.delete.message", task.name)
        case .disable(let task):
            return L10n.string("confirm.disable.message", task.name)
        case nil:
            return ""
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup {
            Button {
                presentNewTask()
            } label: {
                Label(L10n.string("toolbar.new"), systemImage: "plus")
            }
            .keyboardShortcut("n", modifiers: .command)

            Button {
                if let task = selectedTask {
                    Task { await store.runNow(task) }
                }
            } label: {
                Label(L10n.string("toolbar.run"), systemImage: "play.fill")
            }
            .disabled(selectedTask?.enabled != true || store.isBusy)

            Button {
                guard let task = selectedTask else { return }
                if task.enabled {
                    pendingConfirm = .disable(task)
                } else {
                    Task { await store.setEnabled(true, for: task) }
                }
            } label: {
                Label(
                    selectedTask?.enabled == true
                        ? L10n.string("toolbar.disable")
                        : L10n.string("toolbar.enable"),
                    systemImage: "power"
                )
            }
            .disabled(selectedTask == nil || store.isBusy)

            Button(role: .destructive) {
                if let task = selectedTask {
                    pendingConfirm = .delete(task)
                }
            } label: {
                Label(L10n.string("common.delete"), systemImage: "trash")
            }
            .disabled(selectedTask == nil || store.isBusy)
        }
    }

    private var taskList: some View {
        Group {
            if filtered.isEmpty {
                ContentUnavailableView(
                    search.isEmpty ? L10n.string("empty.no_tasks.title") : L10n.string("empty.no_matches.title"),
                    systemImage: "tray",
                    description: Text(
                        search.isEmpty
                            ? L10n.string("empty.no_tasks.body")
                            : L10n.string("empty.no_matches.body")
                    )
                )
            } else {
                Table(filtered, selection: $selection) {
                    TableColumn(L10n.string("table.name")) { task in
                        HStack {
                            Image(systemName: task.enabled ? "checkmark.circle.fill" : "pause.circle")
                                .foregroundStyle(task.enabled ? .green : .secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(task.name)
                                Text(task.trigger.summary)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            if store.launchdMismatches.contains(task.id) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.orange)
                                    .help(L10n.string("status.launchd_mismatch"))
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) {
                            selection = task.id
                            editingTask = task
                        }
                        .contextMenu {
                            Button(L10n.string("common.edit")) {
                                selection = task.id
                                editingTask = task
                            }
                            Button(L10n.string("toolbar.run_now")) {
                                Task { await store.runNow(task) }
                            }
                            .disabled(!task.enabled || !task.settings.allowDemandStart || store.isBusy)
                            if task.enabled {
                                Button(L10n.string("toolbar.disable")) {
                                    pendingConfirm = .disable(task)
                                }
                            } else {
                                Button(L10n.string("toolbar.enable")) {
                                    Task { await store.setEnabled(true, for: task) }
                                }
                            }
                            Button(L10n.string("menu.reveal_task_plist")) {
                                FinderReveal.plist(for: task)
                            }
                            Divider()
                            Button(L10n.string("common.delete"), role: .destructive) {
                                pendingConfirm = .delete(task)
                            }
                        }
                    }
                    .width(min: 160, ideal: 220)

                    TableColumn(L10n.string("table.status")) { task in
                        Text(L10n.enabledLabel(task.enabled))
                            .foregroundStyle(task.enabled ? .primary : .secondary)
                            .onTapGesture(count: 2) {
                                selection = task.id
                                editingTask = task
                            }
                    }
                    .width(70)

                    TableColumn(L10n.string("table.last_result")) { task in
                        let _ = store.history.revision
                        Group {
                            if let latest = store.history.latest(for: task.id) {
                                Text(latest.statusText)
                            } else {
                                Text(L10n.string("common.em_dash"))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .onTapGesture(count: 2) {
                            selection = task.id
                            editingTask = task
                        }
                    }
                    .width(min: 100, ideal: 140)
                }
                .navigationTitle(filter.title)
            }
        }
    }

    private func presentNewTask() {
        draftTask = ScheduledTask(
            labelDomain: preferences.data.defaultLabelDomain,
            action: TaskAction(
                executablePath: preferences.data.defaultExecutablePath.isEmpty
                    ? "/bin/echo"
                    : preferences.data.defaultExecutablePath,
                arguments: "Hello from Task Scheduler"
            )
        )
        isCreating = true
    }

    private func clampSelectionToFiltered() {
        guard let selection else { return }
        if !filtered.contains(where: { $0.id == selection }) {
            self.selection = nil
        }
    }
}
