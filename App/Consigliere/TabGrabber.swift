import AppKit

/// Asks the browser in front which page it is showing. Used by the save hotkey and by "mark my place".
///
/// This is AppleScript, so the first time it runs macOS asks whether Consigliere may control the browser.
/// Saying no means these two hotkeys do nothing; everything else still works.
enum TabGrabber {
    struct Tab {
        let url: String
        let title: String
    }

    /// Chromium browsers all answer the same question; Safari and Search (both WebKit) word it differently:
    /// "current tab" and "name" where Chromium says "active tab" and "title".
    private static let chromiumApps = ["Brave Browser", "Google Chrome", "Arc", "Microsoft Edge"]

    /// How AppleScript is told which WebKit browser it means. Search by its bundle identifier, because
    /// "Search" is a common word and an older copy (Search.app.old) sits in /Applications too.
    private static let webkitApps = ["Search": "application id \"com.officecommun.search\"",
                                     "Safari": "application \"Safari\""]

    static func frontTab() -> Tab? {
        let front = NSWorkspace.shared.frontmostApplication?.localizedName ?? ""
        var candidates = [front, "Search"] + chromiumApps + ["Safari"]
        candidates = candidates.filter { !$0.isEmpty }

        var tried = Set<String>()
        for app in candidates where !tried.contains(app) {
            tried.insert(app)
            guard isRunning(app) else { continue }
            if let tab = ask(app) { return tab }
        }
        return nil
    }

    private static func isRunning(_ name: String) -> Bool {
        return NSWorkspace.shared.runningApplications.contains { $0.localizedName == name }
    }

    private static func ask(_ app: String) -> Tab? {
        let source: String
        if let target = webkitApps[app] {
            // In Search, a private tab has no current tab: the script fails and nothing is saved, which is
            // what a private tab should give.
            source = """
            tell \(target)
                if (count of windows) is 0 then return ""
                set theTab to current tab of front window
                return (URL of theTab) & linefeed & (name of theTab)
            end tell
            """
        } else if chromiumApps.contains(app) {
            source = """
            tell application "\(app)"
                if (count of windows) is 0 then return ""
                set theTab to active tab of front window
                return (URL of theTab) & linefeed & (title of theTab)
            end tell
            """
        } else {
            return nil
        }

        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else { return nil }
        let result = script.executeAndReturnError(&error)
        if let error = error {
            NSLog("Consigliere: \(app) would not say which tab is in front: \(error)")
            return nil
        }
        guard let text = result.stringValue, !text.isEmpty else { return nil }
        let lines = text.components(separatedBy: "\n")
        guard let url = lines.first, url.hasPrefix("http") else { return nil }
        let title = lines.dropFirst().joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return Tab(url: url, title: title)
    }
}
