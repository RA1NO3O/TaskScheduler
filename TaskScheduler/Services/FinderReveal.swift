import AppKit
import Foundation

enum FinderReveal {
    static func launchAgentsFolder() {
        let url = AppPaths.launchAgentsDirectory
        NSWorkspace.shared.activateFileViewerSelecting([url])
        // activateFileViewerSelecting on a directory highlights it in its parent;
        // also open the folder itself for a clearer UX.
        NSWorkspace.shared.open(url)
    }

    static func applicationSupportFolder() {
        NSWorkspace.shared.open(AppPaths.applicationSupport)
    }

    static func plist(for task: ScheduledTask) {
        let url = AppPaths.plistURL(for: task.label)
        if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            launchAgentsFolder()
        }
    }
}
