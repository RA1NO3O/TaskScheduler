import AppKit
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
                .modifier(HelpCommandBridge())
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(L10n.string("app.new_task")) {
                    NotificationCenter.default.post(name: .createTask, object: nil)
                }
                .keyboardShortcut("n", modifiers: .command)
            }

            CommandGroup(after: .newItem) {
                Divider()
                Button(L10n.string("menu.reveal_launch_agents")) {
                    NotificationCenter.default.post(name: .revealLaunchAgents, object: nil)
                }
                .keyboardShortcut("l", modifiers: [.command, .shift])

                Button(L10n.string("menu.reveal_task_plist")) {
                    NotificationCenter.default.post(name: .revealSelectedPlist, object: nil)
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])

                Button(L10n.string("menu.reveal_app_support")) {
                    FinderReveal.applicationSupportFolder()
                }
            }

            // Append after system Help items so entries stay enabled and searchable.
            CommandGroup(after: .help) {
                Divider()
                Button(L10n.string("help.link.user_guide")) {
                    NotificationCenter.default.post(name: .openUserGuide, object: nil)
                }
                .keyboardShortcut("/", modifiers: [.command, .shift])

                Button(L10n.string("help.link.launchd_plist")) {
                    HelpOpener.openLaunchdPlistManPage()
                }

                Button(L10n.string("help.link.launchctl")) {
                    HelpOpener.openLaunchctlManPage()
                }

                Button(L10n.string("help.link.daemons_agents")) {
                    HelpOpener.openDaemonsAndAgentsDoc()
                }
            }
        }

        Window(L10n.string("help.link.user_guide"), id: "user-guide") {
            UserGuideView()
        }
        .defaultSize(width: 640, height: 520)

        Settings {
            SettingsView()
                .environment(store)
                .environment(preferences)
                .modifier(HelpCommandBridge())
        }
    }
}

/// Bridges menu commands to the key window without relying on `@Environment(\.openWindow)`
/// inside `commands`, which is not always available there.
struct HelpCommandBridge: ViewModifier {
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .openUserGuide)) { _ in
                openWindow(id: "user-guide")
            }
    }
}

extension Notification.Name {
    static let createTask = Notification.Name("dev.ra1no3o.taskscheduler.createTask")
    static let revealLaunchAgents = Notification.Name("dev.ra1no3o.taskscheduler.revealLaunchAgents")
    static let revealSelectedPlist = Notification.Name("dev.ra1no3o.taskscheduler.revealSelectedPlist")
    static let openUserGuide = Notification.Name("dev.ra1no3o.taskscheduler.openUserGuide")
}
