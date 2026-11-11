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
                Section("资料库") {
                    ForEach(TaskFilter.allCases) { item in
                        Label(item.title, systemImage: item.systemImage)
                            .tag(item)
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 160, ideal: 180, max: 240)
            .navigationTitle("任务计划")
        } content: {
            taskList
                .navigationSplitViewColumnWidth(min: 280, ideal: 340, max: 480)
        } detail: {
            if let task = store.task(id: selection) {
                TaskDetailView(task: task) {
                    editingTask = task
                }
            } else {
                ContentUnavailableView("选择任务", systemImage: "calendar.badge.clock", description: Text("从列表中选择一个任务，或新建任务。"))
            }
        }
        .searchable(text: $search, placement: .toolbar, prompt: "搜索任务")
        .toolbar {
            ToolbarItemGroup {
                Button {
                    isCreating = true
                } label: {
                    Label("新建", systemImage: "plus")
                }
                .keyboardShortcut("n", modifiers: .command)

                Button {
                    if let task = store.task(id: selection) {
                        store.runNow(task)
                    }
                } label: {
                    Label("运行", systemImage: "play.fill")
                }
                .disabled(selection == nil)

                Button {
                    if let task = store.task(id: selection) {
                        store.setEnabled(!task.enabled, for: task)
                    }
                } label: {
                    Label(store.task(id: selection)?.enabled == true ? "禁用" : "启用", systemImage: "power")
                }
                .disabled(selection == nil)

                Button(role: .destructive) {
                    if let task = store.task(id: selection) {
                        store.delete(task)
                        selection = nil
                    }
                } label: {
                    Label("删除", systemImage: "trash")
                }
                .disabled(selection == nil)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .createTask)) { _ in
            isCreating = true
        }
        .sheet(isPresented: $isCreating) {
            TaskEditorView(task: ScheduledTask(name: "新建任务", action: TaskAction(executablePath: "/bin/echo", arguments: "Hello from Task Scheduler"))) { saved in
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
        .onChange(of: store.lastError) { _, newValue in
            // Surface via alert below.
            _ = newValue
        }
        .alert("操作失败", isPresented: Binding(
            get: { store.lastError != nil },
            set: { if !$0 { store.lastError = nil } }
        )) {
            Button("好", role: .cancel) { store.lastError = nil }
        } message: {
            Text(store.lastError ?? "")
        }
    }

    private var taskList: some View {
        Group {
            if filtered.isEmpty {
                ContentUnavailableView(
                    search.isEmpty ? "暂无任务" : "无匹配结果",
                    systemImage: "tray",
                    description: Text(search.isEmpty ? "点击工具栏“新建”创建第一个计划任务。" : "尝试其他关键词。")
                )
            } else {
                Table(filtered, selection: $selection) {
                    TableColumn("名称") { task in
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

                    TableColumn("状态") { task in
                        Text(task.enabled ? "已启用" : "已禁用")
                            .foregroundStyle(task.enabled ? .primary : .secondary)
                    }
                    .width(70)

                    TableColumn("上次结果") { task in
                        if let latest = store.history.latest(for: task.id) {
                            Text(latest.statusText)
                        } else {
                            Text("—")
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
