import AppKit
import SessionStore
import SlateCore
import SlateResources

extension Workspace {
    // MARK: Open

    public func showOpenPanel() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        guard panel.runModal() == .OK else { return }
        open(panel.urls)
    }

    /// Opens files in new tabs, or selects a tab that already has the file. A blank untitled tab is reused.
    /// Handles text dropped on a tab: another tab's id moves that tab before `target` (nil for the
    /// end), and a file's URL or path opens it, since a file dragged in can arrive as text too.
    @discardableResult
    public func handleTabDrop(_ items: [String], before target: UUID?) -> Bool {
        if let id = items.first.flatMap(UUID.init(uuidString:)) {
            moveDocument(id, before: target)
            return true
        }
        let files = items.compactMap { item -> URL? in
            if let url = URL(string: item), url.isFileURL { return url }
            return item.hasPrefix("/") ? URL(fileURLWithPath: item) : nil
        }
        guard !files.isEmpty else { return false }
        open(files)
        return true
    }

    public func open(_ urls: [URL]) {
        for url in urls {
            let standardized = url.standardizedFileURL
            if let existing = documents.first(where: { $0.fileURL?.standardizedFileURL == standardized }) {
                selectedID = existing.id
                continue
            }
            let document: Document
            if let current = selected, current.isBlankUntitled {
                document = current
                let id = current.id
                let store = store
                ioQueue.async { store.removeBuffer(id) }
            } else {
                document = Document()
                insert(document)
            }
            document.fileURL = standardized
            document.startAccessing(standardized)
            document.bookmark = Self.makeBookmark(for: standardized)
            noteRecent(standardized, bookmark: document.bookmark)
            Task { await load(document, from: standardized) }
        }
        scheduleSnapshot()
    }

    public func openRecent(_ recent: RecentFile) {
        if let (url, _) = Self.resolveBookmark(recent.bookmark) {
            open([url])
        } else {
            recentFiles.removeAll { $0.path == recent.path }
            presentMessage(Strings.Alert.fileNotFound((recent.path as NSString).lastPathComponent), detail: Strings.Alert.fileNotFoundDetail)
        }
    }

    public func removeRecent(_ recent: RecentFile) {
        recentFiles.removeAll { $0.path == recent.path }
        scheduleSnapshot()
    }

    public func clearRecentFiles() {
        recentFiles = []
        scheduleSnapshot()
    }

    func noteRecent(_ url: URL, bookmark: Data?) {
        guard let bookmark else { return }
        recentFiles.removeAll { $0.path == url.path }
        recentFiles.insert(RecentFile(path: url.path, bookmark: bookmark), at: 0)
        if recentFiles.count > 15 { recentFiles.removeLast(recentFiles.count - 15) }
    }

    /// Reads and decodes off the main thread, then hands the text to the tab.
    func load(_ document: Document, from url: URL) async {
        document.isLoading = true
        let fallback = settings.defaultIndentation
        let result = await Task.detached(priority: .userInitiated) { () -> Result<(DecodedText, LineIndex, Date?), Error> in
            do {
                // A plain read: page-faulting a memory-mapped file in made opening large files
                // several times slower.
                let data = try Data(contentsOf: url)
                let decoded = try TextCodec.decode(data, defaultIndentation: fallback)
                let index = LineIndex(text: decoded.text)
                let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
                return .success((decoded, index, date))
            } catch {
                return .failure(error)
            }
        }.value
        document.isLoading = false

        switch result {
        case .success(let (decoded, index, date)):
            document.encoding = decoded.encoding
            document.lineEnding = decoded.lineEnding
            document.indentation = decoded.indentation
            document.fileModificationDate = date
            document.isDirty = false
            document.changedOnDisk = false
            if let editor = document.editor {
                editor.indentation = decoded.indentation
                editor.replaceAllText(decoded.text, lineIndex: index)
            } else {
                document.pendingText = decoded.text
                document.pendingLineIndex = index
            }
            refreshLanguage(document)
            let id = document.id
            let store = store
            ioQueue.async { store.removeBuffer(id) }
            scheduleSnapshot()
        case .failure(let error):
            let name = url.lastPathComponent
            remove(document)
            closedTabs.removeLast()
            // open(_:) listed it before reading; a file that can't open doesn't belong in Recent Files.
            recentFiles.removeAll { $0.path == url.path }
            scheduleSnapshot()
            presentMessage(Strings.Alert.cannotOpen(AppInfo.name, name), detail: error.localizedDescription)
        }
    }

    // MARK: Save

    /// Saves to the tab's file, or asks for a location for an untitled tab. Returns false if cancelled or failed.
    @discardableResult
    public func save(_ document: Document) -> Bool {
        guard let url = document.fileURL else { return saveAs(document) }
        return write(document, to: url)
    }

    @discardableResult
    public func saveAs(_ document: Document) -> Bool {
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.allowsOtherFileTypes = true
        panel.isExtensionHidden = false
        panel.nameFieldStringValue = document.fileURL?.lastPathComponent ?? UntitledTitle.suggestedFileName(from: document.currentText)
        if let folder = document.fileURL?.deletingLastPathComponent() { panel.directoryURL = folder }
        guard panel.runModal() == .OK, let url = panel.url else { return false }

        document.stopAccessing()
        document.fileURL = url
        document.startAccessing(url)
        guard write(document, to: url) else { return false }
        document.bookmark = Self.makeBookmark(for: url)
        noteRecent(url, bookmark: document.bookmark)
        refreshLanguage(document)
        scheduleSnapshot()
        return true
    }

    public func saveAll() {
        for document in documents where document.isDirty && document.fileURL != nil {
            save(document)
        }
    }

    private func write(_ document: Document, to url: URL) -> Bool {
        do {
            let data = try TextCodec.encode(document.currentText, encoding: document.encoding, lineEnding: document.lineEnding)
            do {
                try data.write(to: url, options: .atomic)
            } catch {
                // The sandbox may grant the file but not its folder, which atomic writes need for the temp file.
                try data.write(to: url)
            }
            document.isDirty = false
            document.changedOnDisk = false
            document.fileModificationDate = Self.modificationDate(of: url)
            let id = document.id
            let store = store
            ioQueue.async { store.removeBuffer(id) }
            scheduleSnapshot()
            return true
        } catch {
            presentMessage(Strings.Alert.cannotSave(url.lastPathComponent), detail: error.localizedDescription)
            return false
        }
    }

    // MARK: Disk changes

    /// Reloads tabs whose file changed on disk; tabs with unsaved edits get a banner instead.
    public func checkForExternalChanges() {
        for document in documents {
            guard let url = document.fileURL, !document.isLoading, !document.changedOnDisk,
                  let known = document.fileModificationDate,
                  let current = Self.modificationDate(of: url), current > known else { continue }
            if document.isDirty {
                document.changedOnDisk = true
            } else {
                Task { await load(document, from: url) }
            }
        }
    }

    public func reloadFromDisk(_ document: Document) {
        guard let url = document.fileURL else { return }
        Task { await load(document, from: url) }
    }

    public func keepEdits(_ document: Document) {
        document.changedOnDisk = false
        if let url = document.fileURL { document.fileModificationDate = Self.modificationDate(of: url) }
        scheduleSnapshot()
    }

    public func revealInFinder(_ document: Document) {
        guard let url = document.fileURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    // MARK: Helpers

    static func modificationDate(of url: URL) -> Date? {
        try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }

    static func makeBookmark(for url: URL) -> Data? {
        try? url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    /// Resolves a security-scoped bookmark; returns a fresh bookmark when the old one went stale.
    static func resolveBookmark(_ data: Data) -> (URL, Data)? {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &stale) else {
            return nil
        }
        if stale, let fresh = makeBookmark(for: url) { return (url, fresh) }
        return (url, data)
    }
}
