import Foundation

enum AppPaths {
    static let defaultLabelDomain = LabelDomain.fallback

    static var applicationSupport: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("TaskScheduler", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var tasksIndexURL: URL {
        applicationSupport.appendingPathComponent("tasks.json")
    }

    static var historyDirectory: URL {
        let dir = applicationSupport.appendingPathComponent("history", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var logsDirectory: URL {
        let dir = applicationSupport.appendingPathComponent("logs", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var runnersDirectory: URL {
        let dir = applicationSupport.appendingPathComponent("runners", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var launchAgentsDirectory: URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let dir = home.appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func plistURL(for label: String) -> URL {
        launchAgentsDirectory.appendingPathComponent("\(label).plist")
    }

    static func runnerURL(for taskID: UUID) -> URL {
        runnersDirectory.appendingPathComponent("\(taskID.uuidString.lowercased()).sh")
    }

    static func historyURL(for taskID: UUID) -> URL {
        historyDirectory.appendingPathComponent("\(taskID.uuidString.lowercased()).json")
    }

    /// Marker written by the runner after a `.once` trigger has executed.
    static func onceDoneURL(for taskID: UUID) -> URL {
        runnersDirectory.appendingPathComponent("\(taskID.uuidString.lowercased()).once-done")
    }

    static func launchdStdoutURL(for taskID: UUID) -> URL {
        logsDirectory.appendingPathComponent("\(taskID.uuidString.lowercased()).launchd.out")
    }

    static func launchdStderrURL(for taskID: UUID) -> URL {
        logsDirectory.appendingPathComponent("\(taskID.uuidString.lowercased()).launchd.err")
    }

    static var preferencesURL: URL {
        applicationSupport.appendingPathComponent("preferences.json")
    }
}
