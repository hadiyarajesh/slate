import AppKit
import SessionStore
import SlateCore

/// Hot exit: unsaved text is written to app storage shortly after typing stops, when the app goes
/// to the background, and on quit. All disk writes go through one serial queue, so they land in order.
extension Workspace {
    public func restoreSession() {
        // With nothing to restore (first launch, or every tab closed), the window opens on the start page.
        guard let snapshot = store.loadSnapshot() else { return }
        recentFiles = snapshot.recentFiles
        var toLoad: [(Document, URL)] = []

        for record in snapshot.tabs {
            let document = Document(id: record.id)
            document.encoding = record.encoding
            document.lineEnding = record.lineEnding
            document.indentation = record.indentation
            document.pendingSelection = NSRange(location: record.selectionLocation, length: record.selectionLength)
            document.fileModificationDate = record.fileModificationDate
            document.languageChoice = LanguageChoice(recordValue: record.language)
            document.isPinned = record.isPinned ?? false
            document.isPreviewing = record.isPreviewing ?? false

            var url: URL?
            if let bookmark = record.bookmark, let (resolved, fresh) = Self.resolveBookmark(bookmark) {
                url = resolved
                document.bookmark = fresh
            }
            if let url {
                document.fileURL = url
                document.startAccessing(url)
            }

            if record.hasBuffer, let text = store.loadBuffer(record.id) {
                document.pendingText = text
                document.isDirty = record.isDirty
                document.refreshUntitledTitle()
            } else if let url {
                toLoad.append((document, url))
            } else {
                continue // Nothing left to restore (file gone, buffer missing).
            }
            documents.append(document)
        }

        keepPinnedFirst()
        let restoredSelection = snapshot.selectedTabID.flatMap { id in documents.first { $0.id == id }?.id }
        selectedID = restoredSelection ?? documents.first?.id
        if let otherID = snapshot.splitTabID, documents.contains(where: { $0.id == otherID }), selectedID != nil {
            split = SplitState(otherID: otherID, focusIsRight: snapshot.splitFocusIsRight ?? true)
        }

        // Load the visible tab first so the window fills in quickly.
        let ordered = toLoad.sorted { first, _ in first.0.id == selectedID }
        for (document, url) in ordered {
            document.isLoading = true
            Task { await load(document, from: url) }
        }

        let ids = Set(documents.map(\.id))
        let store = store
        ioQueue.async { store.pruneBuffers(keeping: ids) }
    }

    // MARK: Scheduling

    func markBufferDirty(_ document: Document) {
        pendingBufferIDs.insert(document.id)
        bufferTask?.cancel()
        bufferTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.flushBuffers()
        }
    }

    func scheduleSnapshot() {
        snapshotTask?.cancel()
        snapshotTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            self?.writeSnapshot()
        }
    }

    /// Writes pending buffers and the snapshot now, without blocking the main thread.
    public func saveSessionSoon() {
        bufferTask?.cancel()
        flushBuffers()
    }

    /// Blocks until everything is on disk. Used on quit.
    public func flushSessionNow() {
        bufferTask?.cancel()
        snapshotTask?.cancel()
        let buffers = documents.filter(\.needsBuffer).map { ($0.id, $0.currentText) }
        let snapshot = makeSnapshot()
        let ids = Set(documents.map(\.id))
        let store = store
        ioQueue.sync {
            for (id, text) in buffers { try? store.saveBuffer(id, text: text) }
            try? store.saveSnapshot(snapshot)
            store.pruneBuffers(keeping: ids)
        }
    }

    func flushBuffers() {
        let ids = pendingBufferIDs
        pendingBufferIDs = []
        let buffers: [(UUID, String)] = documents
            .filter { ids.contains($0.id) && $0.needsBuffer }
            .map { ($0.id, $0.currentText) }
        let snapshot = makeSnapshot()
        let store = store
        ioQueue.async {
            for (id, text) in buffers { try? store.saveBuffer(id, text: text) }
            try? store.saveSnapshot(snapshot)
        }
    }

    private func writeSnapshot() {
        let snapshot = makeSnapshot()
        let store = store
        ioQueue.async { try? store.saveSnapshot(snapshot) }
    }

    func makeSnapshot() -> SessionSnapshot {
        SessionSnapshot(tabs: documents.map { $0.record() }, selectedTabID: selectedID, recentFiles: recentFiles,
                        splitTabID: split?.otherID, splitFocusIsRight: split?.focusIsRight)
    }
}
