import AppKit

/// Keeps one WordLens running. macOS only prevents a second launch of the same copy, so another copy of the app
/// could add a second menu bar icon and answer the same key.
@MainActor
enum Instance {
    /// Closes every instance that started earlier. The newest one stays, so reopening and updating both work.
    static func replaceOthers() {
        guard let id = Bundle.main.bundleIdentifier else { return }
        let own = NSRunningApplication.current
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: id).filter {
            $0.processIdentifier != own.processIdentifier && isEarlier($0, than: own)
        }
        guard !others.isEmpty else { return }
        others.forEach { $0.terminate() }
        // The earlier instance must release its shortcut before this one registers it.
        if !wait(for: others, seconds: 2) {
            others.filter { !$0.isTerminated }.forEach { $0.forceTerminate() }
            _ = wait(for: others, seconds: 1)
        }
    }

    private static func isEarlier(_ app: NSRunningApplication, than own: NSRunningApplication) -> Bool {
        let theirs = app.launchDate ?? .distantPast, mine = own.launchDate ?? Date()
        return theirs == mine ? app.processIdentifier < own.processIdentifier : theirs < mine
    }

    private static func wait(for apps: [NSRunningApplication], seconds: TimeInterval) -> Bool {
        let end = Date(timeIntervalSinceNow: seconds)
        while Date() < end {
            if apps.allSatisfy(\.isTerminated) { return true }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.02))
        }
        return apps.allSatisfy(\.isTerminated)
    }
}
