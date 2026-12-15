#if DEBUG
import AppKit
import SlateResources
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
        let notes = FileManager.default.temporaryDirectory.appending(path: "Notes")
        Document.debugPathAliases = [(notes.path, Document.realHomeForDebug + "/Documents/Notes")]
        let workspace = Workspace.isolated(named: "Demo")
        let settings = workspace.settings
        switch environment["SLATE_DEMO_APPEARANCE"] {
        case "light": settings.appearance = .light
        case "dark": settings.appearance = .dark
        default: settings.appearance = .system
        }
        // SLATE_DEMO_THEME_LIGHT / _DARK pick the themes; SLATE_DEMO_THEME_SWITCH=<light>,<dark>
        // switches to others after 3 s, to check that open tabs redraw.
        settings.lightTheme = LightTheme(rawValue: environment["SLATE_DEMO_THEME_LIGHT"] ?? "") ?? .slate
        settings.darkTheme = DarkTheme(rawValue: environment["SLATE_DEMO_THEME_DARK"] ?? "") ?? .slate
        if let next = environment["SLATE_DEMO_THEME_SWITCH"]?.split(separator: ","), next.count == 2 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                settings.lightTheme = LightTheme(rawValue: String(next[0])) ?? settings.lightTheme
                settings.darkTheme = DarkTheme(rawValue: String(next[1])) ?? settings.darkTheme
                NSLog("DEBUGSTEP themes switched")
            }
        }
        settings.tabsOnTop = environment["SLATE_DEMO_TABS"] == "top"
        settings.fontSize = Double(environment["SLATE_DEMO_FONT_SIZE"] ?? "") ?? 14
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

    /// `SLATE_DEMO_SCENE` = editor (default), find, palette, switcher, settings, preview, findtabs, split or start.
    /// `SLATE_DEMO_TAB` = index of the tab to select.
    private static func runDemo(_ workspace: Workspace) {
        if environment["SLATE_DEMO_SCENE"] == "start" { return runStartDemo(workspace) }
        if environment["SLATE_DEMO_SCENE"] == "promo" { Task { await PromoScript(workspace: workspace).run() }; return }
        if environment["SLATE_DEMO_SCENE"] == "restore" { return PromoScript.placeWindow() }
        if let folder = environment["SLATE_DEMO_OPEN"] {
            // Opens every file in <sandbox tmp>/<folder>, in name order, e.g. one sample per language.
            let directory = FileManager.default.temporaryDirectory.appending(path: folder)
            let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
            workspace.open(files.sorted { $0.lastPathComponent < $1.lastPathComponent })
        } else if workspace.documents.count <= 1 {
            for text in DemoContent.tabs { workspace.newTab(text: text) }
        }
        if let action = environment["SLATE_DEMO_ACTION"] {
            // Toggles the tab position, the preview or a split, or opens a tab or closes them all, at
            // SLATE_DEMO_ACTION_AT seconds (default 3), to record the transition frame by frame.
            let delay = Double(environment["SLATE_DEMO_ACTION_AT"] ?? "") ?? 3
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                NSLog("DEBUGSTEP action %@", action)
                switch action {
                case "tabs": workspace.settings.tabsOnTop.toggle()
                case "preview": if let document = workspace.selected { workspace.togglePreview(document) }
                case "split": workspace.toggleSplit()
                case "new": workspace.newTab()
                case "close": workspace.documents.forEach(workspace.close)
                default: break
                }
            }
        }
        if environment["SLATE_DEMO_ACTIVATE"] != nil {
            // Brings the window to the front so screenshots show it active. Takes focus from
            // whoever is using the Mac, so only with their OK.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                NSApp.activate()
                NSApp.windows.first { $0.isVisible && $0.frame.width >= 1000 }?.makeKeyAndOrderFront(nil)
            }
        }
        if let pins = environment["SLATE_DEMO_PIN"] {
            // Comma-separated tab indices to pin, counted before pinning moves them.
            let targets = pins.split(separator: ",").compactMap { Int($0) }
                .filter { workspace.documents.indices.contains($0) }
                .map { workspace.documents[$0] }
            for document in targets { workspace.togglePin(document) }
        }
        if let name = environment["SLATE_DEMO_SNAPSHOT"] {
            // Draws the window into <sandbox tmp>/<name>.png after a few seconds. Unlike screen
            // capture, this works while the screen is locked.
            Task {
                try? await Task.sleep(for: .seconds(Double(environment["SLATE_DEMO_SNAPSHOT_DELAY"] ?? "") ?? 3.5))
                guard let view = NSApp.windows.first(where: { $0.identifier?.rawValue.hasPrefix("main") == true })?.contentView?.superview,
                      let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
                view.cacheDisplay(in: view.bounds, to: rep)
                let url = FileManager.default.temporaryDirectory.appending(path: "\(name).png")
                try? rep.representation(using: .png, properties: [:])?.write(to: url)
                NSLog("DEBUGSTEP snapshot \(url.path)")
            }
        }
        if let typed = environment["SLATE_DEMO_TYPE"] {
            // Types at the start of the selected tab after a moment, to check how edits recolor.
            Task {
                try? await Task.sleep(for: .seconds(2))
                guard let editor = workspace.selectedEditor else { return }
                editor.selection = NSRange(location: 0, length: 0)
                editor.textView.insertText(typed.replacingOccurrences(of: "\\n", with: "\n"), replacementRange: NSRange(location: 0, length: 0))
            }
        }
        if let name = environment["SLATE_DEMO_TOOL"] {
            // Runs a text tool on the selected tab after a moment, e.g. formatJSON.
            Task {
                try? await Task.sleep(for: .seconds(2))
                workspace.runTextTool(named: name)
            }
        }
        if let line = Int(environment["SLATE_DEMO_GOTO"] ?? "") {
            // Jumps to a line once the tab has loaded and logs how long it took, for large files.
            Task {
                try? await Task.sleep(for: .seconds(2.5))
                let start = Date()
                workspace.selectedEditor?.goToLine(line)
                workspace.selectedEditor?.textView.displayIfNeeded()
                NSLog("DEBUGSTEP goto took %.0f ms", Date().timeIntervalSince(start) * 1000)
            }
        }
        if let caret = environment["SLATE_DEMO_CARET"] {
            // "line,column", both from 1: puts the caret there, e.g. to show bracket matching.
            let parts = caret.split(separator: ",").compactMap { Int($0) }
            Task {
                try? await Task.sleep(for: .seconds(2))
                guard parts.count == 2, let editor = workspace.selectedEditor else { return }
                let text = editor.text as NSString
                var lineStart = 0
                for _ in 1..<max(1, parts[0]) where lineStart < text.length {
                    lineStart = NSMaxRange(text.lineRange(for: NSRange(location: lineStart, length: 0)))
                }
                editor.selection = NSRange(location: min(text.length, lineStart + parts[1] - 1), length: 0)
            }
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
            case "findtabs":
                let query = environment["SLATE_DEMO_QUERY"] ?? "order"
                if let pick = Int(environment["SLATE_DEMO_PICK"] ?? "") {
                    workspace.runPaletteItem(.findInTabs, query: query, at: pick)
                } else {
                    workspace.showPalette(.findInTabs, query: query)
                }
            case "settings": openSettings()
            case "preview":
                if let document = workspace.selected { workspace.togglePreview(document) }
                // SLATE_DEMO_EXPAND=1 opens every row of a JSON tree.
                if environment["SLATE_DEMO_EXPAND"] != nil {
                    try? await Task.sleep(for: .seconds(0.5))
                    for window in NSApp.windows { expandOutlines(in: window.contentView) }
                }
            case "split":
                // SLATE_DEMO_SPLIT_TAB = the tab to show in the left pane; default: the same tab in both.
                workspace.openSplit()
                if let other = Int(environment["SLATE_DEMO_SPLIT_TAB"] ?? ""), workspace.documents.indices.contains(other) {
                    // SLATE_DEMO_SPLIT_PREVIEW=1 puts that tab in Preview before it moves into the left pane.
                    if environment["SLATE_DEMO_SPLIT_PREVIEW"] != nil { workspace.togglePreview(workspace.documents[other]) }
                    // SLATE_DEMO_SPLIT_DELAY: seconds to show the split before the left pane switches.
                    try? await Task.sleep(for: .seconds(Double(environment["SLATE_DEMO_SPLIT_DELAY"] ?? "") ?? 0))
                    workspace.focus(.left)
                    workspace.select(workspace.documents[other])
                }
                // SLATE_DEMO_SPLIT_STEP: one more step after 1.5 s (close, focus, preview or find).
                if let step = environment["SLATE_DEMO_SPLIT_STEP"] {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        switch step {
                        case "close": workspace.closeSplit()
                        case "focus": workspace.focusOtherPane()
                        case "preview": if let document = workspace.selected { workspace.togglePreview(document) }
                        case "find": workspace.showFind(replace: false)
                        default: break
                        }
                    }
                }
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

    static func openSettings() {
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

/// `SLATE_DEMO_SCENE=promo` plays a scripted tour for the promo video: start page, typing, tabs,
/// syntax coloring, JSON and Markdown previews, text tools, find, find in tabs, split view, tabs on top
/// and appearance. Each step logs
/// `PROMO <name> <unix time>` so the recording can be cut against it.
@MainActor
struct PromoScript {
    let workspace: Workspace
    private var folder: URL { FileManager.default.temporaryDirectory.appending(path: "Notes") }

    static func placeWindow() {
        NSApp.activate()
        guard let window = NSApp.windows.first(where: { $0.identifier?.rawValue == "main" }),
              let screen = window.screen ?? NSScreen.main else { return }
        let size = NSSize(width: 1280, height: 800)
        let frame = screen.visibleFrame
        window.setFrame(NSRect(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2,
                               width: size.width, height: size.height), display: true)
    }

    private func mark(_ name: String) {
        FileHandle.standardError.write("PROMO \(name) \(Date().timeIntervalSince1970)\n".data(using: .utf8)!)
    }

    private func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    private func type(_ text: String, perSecond: Double = 22) async {
        guard let textView = workspace.selectedEditor?.textView else { return }
        textView.window?.makeFirstResponder(textView)
        for character in text {
            textView.insertText(String(character), replacementRange: textView.selectedRange())
            await wait(character == "\n" ? 0.22 : 1 / perSecond)
        }
    }

    private func scroll(to fraction: Double, over seconds: Double) async {
        guard let scrollView = workspace.selectedEditor?.scrollView,
              let documentView = scrollView.documentView else { return }
        let clip = scrollView.contentView
        let start = clip.bounds.origin.y
        let end = (documentView.frame.height - clip.bounds.height) * fraction
        let steps = Int(seconds * 60)
        for step in 1...steps {
            let t = Double(step) / Double(steps)
            let eased = t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
            clip.setBoundsOrigin(NSPoint(x: 0, y: start + (end - start) * eased))
            scrollView.reflectScrolledClipView(clip)
            await wait(1 / 60)
        }
    }

    private var project: URL { folder.appending(path: "shop-app") }

    private func show(_ name: String) {
        if let document = workspace.documents.first(where: { $0.displayName == name }) { workspace.select(document) }
    }

    /// Types into whatever has focus, such as the palette's search field.
    private func typeInField(_ text: String) async {
        for character in text {
            (NSApp.keyWindow?.firstResponder as? NSTextView)?.insertText(String(character))
            await wait(1 / 14)
        }
    }

    private func pressReturn() {
        (NSApp.keyWindow?.firstResponder as? NSTextView)?.doCommand(by: #selector(NSResponder.insertNewline(_:)))
    }

    func run() async {
        Self.placeWindow()
        NSApp.activate()
        // Opened and closed once, so the start page lists them as recent.
        let recent = ["README.md", "server.log", "deploy.sh", "pro-users.sql", "order.json", "OrderRepository.kt"]
        workspace.open(recent.map { project.appending(path: $0) })
        await wait(1)
        for document in workspace.documents { workspace.close(document) }
        await wait(3)

        mark("start")
        await wait(3)

        mark("newTab")
        workspace.newTab()
        await wait(0.8)
        mark("typing")
        await type("Weekend trip\n\n- Book the train to Pune\n- Pack the camera and charger\n- Check the weather for Sunday\n")
        await wait(1)

        mark("syntax")
        workspace.open(["OrderRepository.kt", "pro-users.sql", "deploy.sh"].map { project.appending(path: $0) })
        await wait(0.4)
        show("OrderRepository.kt")
        await wait(1.6)
        show("pro-users.sql")
        await wait(1.3)
        show("deploy.sh")
        await wait(1.3)

        mark("json")
        workspace.open([project.appending(path: "order.json")])
        await wait(0.4)
        show("order.json")
        await wait(1.3)
        if let document = workspace.selected { workspace.togglePreview(document) }
        await wait(2.6)
        mark("markdown")
        workspace.open([project.appending(path: "README.md")])
        await wait(0.4)
        show("README.md")
        await wait(0.9)
        if let document = workspace.selected { workspace.togglePreview(document) }
        await wait(2)

        mark("format")
        workspace.open([project.appending(path: "response.json")])
        await wait(0.4)
        show("response.json")
        await wait(1.1)
        workspace.showPalette(.commands)
        await wait(0.5)
        await typeInField("format")
        await wait(0.6)
        pressReturn()
        await wait(1.8)

        mark("base64")
        let token = "U2hpcCAxLjQgb24gVGh1cnNkYXkgYXQgMTA6MDAuIFJlbGVhc2Ugbm90ZXMgYXJlIHJlYWR5Lg=="
        workspace.newTab(text: "Message from the release bot\n\n\(token)\n")
        await wait(0.8)
        let text = (workspace.selectedEditor?.text ?? "") as NSString
        workspace.selectedEditor?.selection = text.range(of: token)
        await wait(0.8)
        workspace.showPalette(.commands)
        await wait(0.5)
        await typeInField("decode base")
        await wait(0.6)
        pressReturn()
        await wait(1.8)

        mark("find")
        workspace.open([project.appending(path: "server.log")])
        await wait(0.4)
        show("server.log")
        await wait(0.6)
        workspace.showFind(replace: false)
        await wait(0.4)
        for count in 1...5 {
            workspace.find.query = String("ERROR".prefix(count))
            await wait(0.12)
        }
        await wait(0.7)
        for _ in 0..<2 {
            workspace.find.next()
            await wait(0.7)
        }
        workspace.find.hide()
        await wait(0.5)

        mark("findTabs")
        workspace.showPalette(.findInTabs)
        await wait(0.5)
        await typeInField("order")
        await wait(1.8)
        pressReturn()
        await wait(1.2)

        mark("split")
        show("OrderRepository.kt")
        await wait(0.3)
        workspace.openSplit()
        await wait(0.6)
        workspace.focus(.left)
        show("order.json")
        await wait(2.6)
        workspace.closeSplit()
        await wait(0.8)

        mark("topTabs")
        workspace.settings.tabsOnTop = true
        await wait(1.1)
        for name in ["pro-users.sql", "README.md"] {
            show(name)
            await wait(0.8)
        }
        workspace.settings.tabsOnTop = false
        await wait(1)

        mark("appearance")
        workspace.selectTab(at: 0)
        await wait(0.6)
        workspace.settings.appearance = workspace.settings.appearance == .dark ? .light : .dark
        await wait(1.8)
        workspace.settings.appearance = workspace.settings.appearance == .dark ? .light : .dark
        await wait(1.5)

        workspace.flushSessionNow()
        mark("end")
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
        API response, GET /v1/orders/1042

        {
          "id": 1042,
          "status": "shipped",
          "customer": { "name": "Aiko Tanaka", "plan": "pro" },
          "items": [
            { "sku": "KB-75", "name": "Mechanical keyboard", "qty": 1, "price": 129.0 },
            { "sku": "MS-02", "name": "Wireless mouse", "qty": 2, "price": 39.5 }
          ],
          "total": 208.0,
          "shippedAt": "2026-12-12T16:40:00Z"
        }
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
        -- Pro users who signed up this month

        SELECT id, email, plan, created_at
        FROM users
        WHERE plan = 'pro'
          AND created_at >= date_trunc('month', now())
        ORDER BY created_at DESC
        LIMIT 50;
        """,
        """
        nginx.conf draft

        server {
            listen 443 ssl;
            server_name api.example.com;

            location / {
                proxy_pass http://127.0.0.1:8080;
                proxy_set_header Host $host;
            }
        }
        """,
    ]
}

@MainActor
private func expandOutlines(in view: NSView?) {
    guard let view else { return }
    if let outline = view as? NSOutlineView { outline.expandItem(nil, expandChildren: true) }
    view.subviews.forEach(expandOutlines)
}
#endif
