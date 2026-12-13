#if DEBUG
import AppKit
import WorkspaceFeature

/// Debug-only environment hooks for checking features and taking screenshots without sending
/// keystrokes. See "Debug hooks" in docs/architecture.md.
@MainActor
enum DebugHooks {
    private static var environment: [String: String] { ProcessInfo.processInfo.environment }

    /// `SLATE_DEMO=1` runs on an isolated session and preferences, seeded with sample tabs, so a
    /// second copy can run next to the real one without touching its tabs or settings.
    static func makeWorkspace() -> Workspace? {
        guard environment["SLATE_DEMO"] != nil else { return nil }
        let workspace = Workspace.isolated(named: "Demo")
        let settings = workspace.settings
        switch environment["SLATE_DEMO_APPEARANCE"] {
        case "light": settings.appearance = .light
        case "dark": settings.appearance = .dark
        default: settings.appearance = .system
        }
        settings.tabsOnTop = environment["SLATE_DEMO_TABS"] == "top"
        settings.fontSize = 14
        return workspace
    }

    static func run(_ workspace: Workspace) {
        if environment["SLATE_DEMO"] != nil { runDemo(workspace) }
        runFindDemo(workspace)
        if environment["SLATE_SHOW_SETTINGS"] != nil {
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                openSettings()
                try? await Task.sleep(for: .seconds(4))
                workspace.settings.appearance = .dark
                NSLog("DEBUGSTEP appearance dark")
            }
        }
    }

    // MARK: Demo scenes

    /// `SLATE_DEMO_SCENE` = editor (default), find, palette, switcher, settings or start.
    /// `SLATE_DEMO_TAB` = index of the tab to select.
    private static func runDemo(_ workspace: Workspace) {
        if environment["SLATE_DEMO_SCENE"] == "start" { return runStartDemo(workspace) }
        if workspace.documents.count <= 1 {
            for text in DemoContent.tabs { workspace.newTab(text: text) }
        }
        let index = Int(environment["SLATE_DEMO_TAB"] ?? "") ?? 0
        if workspace.documents.indices.contains(index) { workspace.select(workspace.documents[index]) }
        Task {
            try? await Task.sleep(for: .seconds(1))
            switch environment["SLATE_DEMO_SCENE"] {
            case "find":
                workspace.showFind(replace: false)
                workspace.find.query = environment["SLATE_DEMO_QUERY"] ?? "ERROR"
                try? await Task.sleep(for: .seconds(0.6))
                workspace.find.next()
            case "palette": workspace.showPalette(.commands)
            case "switcher": workspace.showPalette(.tabs)
            case "settings": openSettings()
            default: break
            }
            NSLog("DEBUGSTEP scene ready")
        }
    }

    /// Start page: opens a few sample files so they show as recent, then closes every tab.
    private static func runStartDemo(_ workspace: Workspace) {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Notes")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let urls = ["todo.md", "deploy.sh", "server.log", "ideas.txt"].map { name in
            let url = folder.appending(path: name)
            try? "\(name)\n".write(to: url, atomically: true, encoding: .utf8)
            return url
        }
        workspace.open(urls.reversed())
        Task {
            try? await Task.sleep(for: .seconds(1))
            for document in workspace.documents { workspace.close(document) }
            NSLog("DEBUGSTEP scene ready")
        }
    }

    private static func openSettings() {
        guard let menu = NSApp.mainMenu?.items.first?.submenu,
              let index = menu.items.firstIndex(where: { $0.keyEquivalent == "," })
        else { return }
        menu.performActionForItem(at: index)
    }

    // MARK: Find

    /// `SLATE_FIND_DEMO=<query>` shows find, then steps to the next match every 1.5 s.
    /// `SLATE_FIND_DEMO_HIDE=1` then closes find and scrolls to the top, to check cleared highlights.
    private static func runFindDemo(_ workspace: Workspace) {
        guard let query = environment["SLATE_FIND_DEMO"] else { return }
        Task {
            try? await Task.sleep(for: .seconds(2))
            workspace.showFind(replace: false)
            workspace.find.query = query
            for _ in 0..<6 {
                try? await Task.sleep(for: .seconds(1.5))
                workspace.find.next()
                NSLog("DEBUGSTEP %@", workspace.find.statusText)
            }
            if environment["SLATE_FIND_DEMO_HIDE"] != nil {
                workspace.find.hide()
                try? await Task.sleep(for: .seconds(1))
                workspace.selectedEditor?.textView.scrollToBeginningOfDocument(nil)
                NSLog("DEBUGSTEP hidden")
            }
        }
    }
}

/// Sample scratchpad tabs for screenshots.
private enum DemoContent {
    static let tabs = [
        """
        Release checklist for 1.4

        - [x] Bump version and build number
        - [x] Update release notes
        - [ ] Run the full test suite on macOS 26
        - [ ] Notarize the DMG
        - [ ] Post the update to the blog and the newsletter

        Notes
        Ship on Thursday morning, after the design review.
        Keep an eye on crash reports for the first 48 hours.
        """,
        """
        Useful commands

        # Tail the server log and keep only errors
        tail -f /var/log/app/server.log | grep --line-buffered ERROR

        # Check the health endpoint
        curl -s https://api.example.com/v1/health | jq .

        # Find large files in the repo
        git ls-files -z | xargs -0 du -h | sort -rh | head -20

        # Rebuild and run the tests
        swift build && swift test --parallel
        """,
        """
        Design review, 12 December

        Attendees: Priya, Marco, Aiko, Sam

        Decisions
        1. Keep the sidebar for tabs; offer tabs on top as a setting.
        2. Find shows every match; the current one gets an outline.
        3. Settings stay on one page.

        Follow-ups
        - Priya: final icon exports
        - Marco: large-file performance pass
        - Sam: write the onboarding copy
        """,
        """
        Server log, 13 December

        09:41:02 INFO  Starting worker pool (8 workers)
        09:41:02 INFO  Connected to database in 42 ms
        09:41:05 WARN  Cache miss rate above 20%
        09:42:17 ERROR Timeout calling payments service after 5000 ms
        09:42:17 INFO  Retrying request 7f3a (attempt 2 of 3)
        09:42:19 INFO  Request 7f3a succeeded
        09:45:51 ERROR Invalid token for user 1042
        09:46:03 INFO  Scheduled report generated in 1.8 s
        09:50:12 WARN  Slow query: SELECT * FROM orders (812 ms)
        09:52:40 ERROR Disk usage at 91% on /var/data
        09:52:41 INFO  Cleanup job started
        09:53:10 INFO  Freed 12.4 GB
        """,
        """
        Ideas for the weekend

        Try the new ramen place near the station
        Finish the second half of the book
        Long ride along the river if it doesn't rain
        Call Mom on Sunday
        """,
    ]
}
#endif
