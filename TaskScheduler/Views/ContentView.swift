import SwiftUI

struct ContentView: View {
    @Environment(TaskStore.self) private var store
    @State private var filter: TaskFilter = .all
    @State private var search = ""
    @State private var selection: UUID?
    @State private var editingTask: ScheduledTask?
    @State private var isCreating = false

    private var filtered: [ScheduledTask] {
        store.filteredTasks(filter: filter, search: search)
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
            if let task = store.task(id: selection) {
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
        .toolbar {
            ToolbarItemGroup {
                Button {
                    isCreating = true
                } label: {
                    Label(L10n.string("toolbar.new"), systemImage: "plus")
                }
                .keyboardShortcut("n", modifiers: .command)

                Button {
                    if let task = store.task(id: selection) {
                        store.runNow(task)
                    }
                } label: {
                    Label(L10n.string("toolbar.run"), systemImage: "play.fill")
                }
                .disabled(selection == nil)

                Button {
                    if let task = store.task(id: selection) {
                        store.setEnabled(!task.enabled, for: task)
                    }
                } label: {
                    Label(
                        store.task(id: selection)?.enabled == true
                            ? L10n.string("toolbar.disable")
                            : L10n.string("toolbar.enable"),
                        systemImage: "power"
                    )
                }
                .disabled(selection == nil)

                Button(role: .destructive) {
                    if let task = store.task(id: selection) {
                        store.delete(task)
                        selection = nil
                    }
                } label: {
                    Label(L10n.string("common.delete"), systemImage: "trash")
                }
                .disabled(selection == nil)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .createTask)) { _ in
            isCreating = true
        }
        .sheet(isPresented: $isCreating) {
            TaskEditorView(
                task: ScheduledTask(
                    action: TaskAction(executablePath: "/bin/echo", arguments: "Hello from Task Scheduler")
                )
            ) { saved in
                store.upsert(saved)
                selection = saved.id
            }
        }
        .sheet(item: $editingTask) { task in
            TaskEditorView(task: task) { saved in
                store.upsert(saved)
                selection = saved.id
            }
        }
        .alert(L10n.string("alert.operation_failed"), isPresented: Binding(
            get: { store.lastError != nil },
            set: { if !$0 { store.lastError = nil } }
        )) {
            Button(L10n.string("common.ok"), role: .cancel) { store.lastError = nil }
        } message: {
            Text(store.lastError ?? "")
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
                        }
                    }
                    .width(min: 160, ideal: 220)

                    TableColumn(L10n.string("table.status")) { task in
                        Text(L10n.enabledLabel(task.enabled))
                            .foregroundStyle(task.enabled ? .primary : .secondary)
                    }
                    .width(70)

                    TableColumn(L10n.string("table.last_result")) { task in
                        if let latest = store.history.latest(for: task.id) {
                            Text(latest.statusText)
                        } else {
                            Text(L10n.string("common.em_dash"))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .width(min: 100, ideal: 140)
                }
                .navigationTitle(filter.title)
            }
        }
    }
}
