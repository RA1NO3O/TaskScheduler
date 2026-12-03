import AppKit
import Foundation

enum HelpOpener {
    /// Opens the bundled Markdown user guide with the default app (usually TextEdit / Preview).
    @discardableResult
    static func openUserGuide() -> Bool {
        guard let url = userGuideURL else { return false }
        return NSWorkspace.shared.open(url)
    }

    /// Opens a man page via the system `x-man-page` URL scheme (Terminal).
    @discardableResult
    static func openManPage(section: Int? = nil, name: String) -> Bool {
        let path: String
        if let section {
            path = "x-man-page://\(section)/\(name)"
        } else {
            path = "x-man-page://\(name)"
        }
        guard let url = URL(string: path) else { return false }
        return NSWorkspace.shared.open(url)
    }

    static func openLaunchdPlistManPage() {
        _ = openManPage(section: 5, name: "launchd.plist")
    }

    static func openLaunchctlManPage() {
        _ = openManPage(section: 1, name: "launchctl")
    }

    static func openDaemonsAndAgentsDoc() {
        if let url = URL(string: "https://developer.apple.com/library/archive/documentation/MacOSX/Conceptual/BPSystemStartup/Chapters/CreatingLaunchdJobs.html") {
            NSWorkspace.shared.open(url)
        }
    }

    static var userGuideURL: URL? {
        if let bundled = Bundle.main.url(forResource: "USER_GUIDE", withExtension: "md", subdirectory: nil)
            ?? Bundle.main.url(forResource: "USER_GUIDE", withExtension: "md", subdirectory: "Resources") {
            return bundled
        }
        // Dev fallback when running from the source tree without a copied resource.
        let sourceTree = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Services
            .deletingLastPathComponent() // TaskScheduler
            .deletingLastPathComponent() // repo root
            .appendingPathComponent("docs/USER_GUIDE.md")
        if FileManager.default.fileExists(atPath: sourceTree.path) {
            return sourceTree
        }
        return nil
    }

    static var userGuideMarkdown: String {
        guard let url = userGuideURL,
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return L10n.string("help.user_guide.missing")
        }
        return text
    }
}
