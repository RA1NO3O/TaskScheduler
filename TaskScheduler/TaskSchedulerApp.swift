import SwiftUI

@main
struct TaskSchedulerApp: App {
    @State private var preferences: AppPreferences
    @State private var store: TaskStore

    init() {
        let prefs = AppPreferences()
        _preferences = State(initialValue: prefs)
        _store = State(initialValue: TaskStore(preferences: prefs))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
                .environment(preferences)
                .frame(minWidth: 900, minHeight: 560)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(L10n.string("app.new_task")) {
                    NotificationCenter.default.post(name: .createTask, object: nil)
                }
                .keyboardShortcut("n", modifiers: .command)
            }
        }

        Settings {
            SettingsView()
                .environment(store)
                .environment(preferences)
        }
    }
}

extension Notification.Name {
    static let createTask = Notification.Name("dev.ra1no3o.taskscheduler.createTask")
}
