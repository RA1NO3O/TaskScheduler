import Foundation

protocol LaunchdClient: Sendable {
    func install(_ task: ScheduledTask, suppressRunAtLoad: Bool, networkProbeHost: String) throws
    func uninstall(label: String) throws
    func kickstart(label: String) throws
    func isLoaded(label: String) -> Bool
}

extension LaunchdClient {
    func install(_ task: ScheduledTask, suppressRunAtLoad: Bool = false) throws {
        try install(task, suppressRunAtLoad: suppressRunAtLoad, networkProbeHost: "1.1.1.1")
    }
}

/// Production launchd integration.
///
/// Enabled tasks are bootstrapped and enabled.
/// Disabled tasks keep their plist on disk, receive a disable override, and are
/// unloaded (`bootout`) so they cannot fire until re-enabled.
///
/// Important: do not call enable/disable and then re-bootstrap without a single
/// coherent install path — that ordering previously left disabled jobs loaded.
struct LaunchdService: LaunchdClient {
    private var uid: uid_t { getuid() }
    private var domain: String { "gui/\(uid)" }

    func install(
        _ task: ScheduledTask,
        suppressRunAtLoad: Bool = false,
        networkProbeHost: String = "1.1.1.1"
    ) throws {
        try TaskValidation.validateForInstall(task)

        let probeHost = TaskValidation.sanitizeNetworkProbeHost(networkProbeHost) ?? "1.1.1.1"
        let runnerURL = try RunnerGenerator.writeRunner(for: task, networkProbeHost: probeHost)
        var plist = LaunchdPlistBuilder.makePlist(
            for: task,
            runnerPath: runnerURL.path,
            suppressRunAtLoad: suppressRunAtLoad
        )
        plist["StandardOutPath"] = AppPaths.launchdStdoutURL(for: task.id).path
        plist["StandardErrorPath"] = AppPaths.launchdStderrURL(for: task.id).path

        let plistURL = AppPaths.plistURL(for: task.label)

        // Best-effort unload before rewrite. Failure is common when the job was
        // never loaded; real failures surface on the subsequent bootstrap/disable.
        _ = try? runLaunchctl(["bootout", "\(domain)/\(task.label)"])

        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: plistURL, options: .atomic)

        if task.enabled {
            try runLaunchctl(["enable", "\(domain)/\(task.label)"])
            try runLaunchctl(["bootstrap", domain, plistURL.path])
        } else {
            try runLaunchctl(["disable", "\(domain)/\(task.label)"])
            // Keep plist on disk, but ensure the job is not loaded/running.
            _ = try? runLaunchctl(["bootout", "\(domain)/\(task.label)"])
        }
    }

    func uninstall(label: String) throws {
        _ = try? runLaunchctl(["enable", "\(domain)/\(label)"])
        _ = try? runLaunchctl(["bootout", "\(domain)/\(label)"])
        let plistURL = AppPaths.plistURL(for: label)
        if FileManager.default.fileExists(atPath: plistURL.path) {
            try FileManager.default.removeItem(at: plistURL)
        }
    }

    func kickstart(label: String) throws {
        try runLaunchctl(["kickstart", "-k", "\(domain)/\(label)"])
    }

    func isLoaded(label: String) -> Bool {
        (try? runLaunchctl(["print", "\(domain)/\(label)"])) != nil
    }

    @discardableResult
    private func runLaunchctl(_ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = arguments

        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        try process.run()

        // Drain pipes on background queues while waiting, to avoid pipe-buffer deadlocks.
        let group = DispatchGroup()
        var outData = Data()
        var errData = Data()
        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            outData = stdout.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            errData = stderr.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        process.waitUntilExit()
        group.wait()

        let outText = String(data: outData, encoding: .utf8) ?? ""
        let errText = String(data: errData, encoding: .utf8) ?? ""

        if process.terminationStatus != 0 {
            let message = errText.isEmpty ? outText : errText
            throw LaunchdError.commandFailed(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? L10n.string("error.launchctl_failed", arguments.joined(separator: " "), process.terminationStatus)
                : message)
        }
        return outText
    }
}

enum LaunchdError: LocalizedError {
    case commandFailed(String)
    case invalidExecutable(String)
    case encodeFailed

    var errorDescription: String? {
        switch self {
        case .commandFailed(let message): return message
        case .invalidExecutable(let path): return L10n.string("error.invalid_executable", path)
        case .encodeFailed: return L10n.string("error.encode_failed")
        }
    }
}
