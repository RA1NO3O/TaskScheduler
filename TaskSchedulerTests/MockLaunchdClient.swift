import Foundation
@testable import TaskScheduler

final class MockLaunchdClient: LaunchdClient, @unchecked Sendable {
    struct Call: Equatable {
        enum Kind: Equatable {
            case install(enabled: Bool, label: String, suppressRunAtLoad: Bool, networkProbeHost: String)
            case uninstall(label: String)
            case kickstart(label: String)
        }

        var kind: Kind
    }

    private(set) var calls: [Call] = []
    private(set) var installed: [String: ScheduledTask] = [:]
    private(set) var loadedLabels: Set<String> = []
    private(set) var disabledLabels: Set<String> = []

    var installError: Error?
    var uninstallError: Error?
    var kickstartError: Error?

    func install(_ task: ScheduledTask, suppressRunAtLoad: Bool, networkProbeHost: String) throws {
        if let installError { throw installError }
        calls.append(.init(kind: .install(
            enabled: task.enabled,
            label: task.label,
            suppressRunAtLoad: suppressRunAtLoad,
            networkProbeHost: networkProbeHost
        )))
        installed[task.label] = task
        if task.enabled {
            loadedLabels.insert(task.label)
            disabledLabels.remove(task.label)
        } else {
            loadedLabels.remove(task.label)
            disabledLabels.insert(task.label)
        }
    }

    func uninstall(label: String) throws {
        if let uninstallError { throw uninstallError }
        calls.append(.init(kind: .uninstall(label: label)))
        installed.removeValue(forKey: label)
        loadedLabels.remove(label)
        disabledLabels.remove(label)
    }

    func kickstart(label: String) throws {
        if let kickstartError { throw kickstartError }
        calls.append(.init(kind: .kickstart(label: label)))
    }

    func isLoaded(label: String) -> Bool {
        loadedLabels.contains(label)
    }

    func clearCalls() {
        calls.removeAll()
    }

    /// Simulate an external `bootout` that left the index saying enabled.
    func simulateExternalUnload(label: String) {
        loadedLabels.remove(label)
    }

    /// Simulate a job still loaded while the index says disabled.
    func simulateExternalLoad(label: String) {
        loadedLabels.insert(label)
        disabledLabels.remove(label)
    }

    func reset() {
        calls.removeAll()
        installed.removeAll()
        loadedLabels.removeAll()
        disabledLabels.removeAll()
        installError = nil
        uninstallError = nil
        kickstartError = nil
    }
}
