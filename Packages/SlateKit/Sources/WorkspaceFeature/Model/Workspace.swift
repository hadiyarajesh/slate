import AppKit
import EditorKit
import FindFeature
import Observation
import PaletteFeature
import SessionStore
import SlateCore
import SlateResources

/// The window's state: open tabs, selection, find, palette and session persistence.
@Observable
public final class Workspace {
    public internal(set) var documents: [Document] = []
    public var selectedID: Document.ID? {
        didSet { if selectedID != oldValue { selectionDidChange() } }
    }
    public let settings: AppSettings
    public let find = FindModel()
    public var palette: PaletteRequest?
    /// Set while the window is split into two panes.
    public internal(set) var split: SplitState?
    public internal(set) var recentFiles: [RecentFile] = []

    @ObservationIgnored let store: SessionStore
    @ObservationIgnored let ioQueue = DispatchQueue(label: "com.hadiyarajesh.slate.session", qos: .utility)
    var closedTabs: [ClosedTab] = []
    @ObservationIgnored var pendingBufferIDs: Set<UUID> = []
    @ObservationIgnored var bufferTask: Task<Void, Never>?
    @ObservationIgnored var snapshotTask: Task<Void, Never>?
    /// The last find-in-tabs search, since the palette asks again on every redraw.
    @ObservationIgnored var tabSearchCache: (query: String, items: [PaletteItem])?
    @ObservationIgnored var findRefreshTask: Task<Void, Never>?

    public init(settings: AppSettings = AppSettings(), store: SessionStore = SessionStore(directory: SessionStore.defaultDirectory())) {
        self.settings = settings
        self.store = store
        settings.onEditorSettingsChange = { [weak self] in self?.applyEditorSettings() }
    }

    public var selected: Document? {
        guard let selectedID else { return nil }
        return documents.first { $0.id == selectedID }
    }

    /// The editor of the focused pane.
    public var selectedEditor: EditorController? {
        guard let selected else { return nil }
        if focusedPane == .right, documentID(in: .left) == selected.id { return mirror(for: selected) }
        return editor(for: selected)
    }

    // MARK: Tabs

    public func newTab() {
        let document = Document()
        document.indentation = settings.defaultIndentation
        insert(document)
        scheduleSnapshot()
    }

    /// A new untitled tab that starts with `text`, as if it had been pasted in.
    public func newTab(text: String) {
        if documents.count == 1, let only = documents.first, only.fileURL == nil, only.currentText.isEmpty {
            documents.removeAll()   // replace the lone blank tab, as opening a file does
        }
        let document = Document()
        document.indentation = settings.defaultIndentation
        document.pendingText = text
        document.isDirty = !text.isEmpty
        document.refreshUntitledTitle()
        insert(document)
        scheduleSnapshot()
    }

    /// A workspace with its own session folder and preferences, for demos and screenshots. It never
    /// reads or writes the user's real tabs or settings.
    public static func isolated(named name: String) -> Workspace {
        let defaults = UserDefaults(suiteName: "com.hadiyarajesh.slate.\(name)") ?? .standard
        let directory = SessionStore.defaultDirectory().deletingLastPathComponent()
            .appending(path: "\(name)Session", directoryHint: .isDirectory)
        return Workspace(settings: AppSettings(defaults: defaults), store: SessionStore(directory: directory))
    }

    func insert(_ document: Document) {
        if let selected, let index = documents.firstIndex(where: { $0.id == selected.id }) {
            // Never inside the pinned block, even when a pinned tab is selected.
            documents.insert(document, at: max(index + 1, pinnedCount))
        } else {
            documents.append(document)
        }
        selectedID = document.id
    }

    // MARK: Pinned tabs

    /// Pinned tabs always come first, so they are the first `pinnedCount` documents.
    public var pinnedCount: Int { documents.prefix(while: \.isPinned).count }

    /// Pinning moves the tab to the end of the pinned block; unpinning, to just after it.
    public func togglePin(_ document: Document) {
        guard let from = documents.firstIndex(where: { $0.id == document.id }) else { return }
        documents.remove(at: from)
        document.isPinned.toggle()
        documents.insert(document, at: pinnedCount)
        scheduleSnapshot()
    }

    /// Restores pinned-first order, keeping the order within each group.
    func keepPinnedFirst() {
        documents = documents.filter(\.isPinned) + documents.filter { !$0.isPinned }
    }

    public func select(_ document: Document) { selectedID = document.id }

    public func selectTab(at index: Int) {
        guard documents.indices.contains(index) else { return }
        selectedID = documents[index].id
    }

    /// ⌘9 selects the last tab, as in Safari.
    public func selectTab(number: Int) {
        selectTab(at: number == 9 ? documents.count - 1 : number - 1)
    }

    public func selectAdjacentTab(offset: Int) {
        guard !documents.isEmpty else { return }
        let current = documents.firstIndex { $0.id == selectedID } ?? 0
        selectTab(at: (current + offset + documents.count) % documents.count)
    }

    public func moveDocuments(from source: IndexSet, to destination: Int) {
        documents.move(fromOffsets: source, toOffset: destination)
        keepPinnedFirst()
        scheduleSnapshot()
    }

    /// Drag and drop: drops on a tab land in its place, before it; `nil` moves to the end.
    public func moveDocument(_ id: Document.ID, before target: Document.ID?) {
        guard id != target, let from = documents.firstIndex(where: { $0.id == id }) else { return }
        let document = documents.remove(at: from)
        let to = target.flatMap { target in documents.firstIndex { $0.id == target } } ?? documents.endIndex
        // A pinned tab stays among the pinned ones, and other tabs stay after them.
        let pinned = pinnedCount
        documents.insert(document, at: document.isPinned ? min(to, pinned) : max(to, pinned))
        scheduleSnapshot()
    }

    /// Asks to save unsaved content first. Closing without saving can be undone with ⇧⌘T.
    public func close(_ document: Document) {
        Task { await closeConfirmed(document) }
    }

    public func closeOthers(_ keep: Document) {
        Task {
            for document in documents where document.id != keep.id && !document.isPinned {
                guard await closeConfirmed(document) else { return }
            }
        }
    }

    /// Asks before closing a tab with unsaved content, as a sheet on the window so it shows at once.
    /// Returns false when the user cancels.
    @discardableResult
    private func closeConfirmed(_ document: Document) async -> Bool {
        let hasContent = document.isDirty || (document.fileURL == nil && !document.currentText.isEmpty)
        if hasContent {
            if selectedID != document.id { selectedID = document.id }
            let alert = NSAlert()
            alert.messageText = Strings.Alert.saveChangesTitle(document.displayName)
            alert.informativeText = Strings.Alert.saveChangesDetail(AppInfo.name)
            alert.addButton(withTitle: Strings.Alert.save)
            alert.addButton(withTitle: Strings.Alert.dontSave)
            alert.addButton(withTitle: Strings.Alert.cancel)
            let response: NSApplication.ModalResponse
            if let window = NSApp.keyWindow ?? NSApp.mainWindow {
                response = await alert.beginSheetModal(for: window)
            } else {
                response = alert.runModal()
            }
            switch response {
            case .alertFirstButtonReturn: guard save(document) else { return false }
            case .alertSecondButtonReturn: break
            default: return false
            }
        }
        remove(document)
        return true
    }

    func remove(_ document: Document) {
        guard let index = documents.firstIndex(where: { $0.id == document.id }) else { return }
        let text = document.needsBuffer ? document.currentText : nil
        closedTabs.append(ClosedTab(record: document.record(), url: document.fileURL, text: text, untitledTitle: document.untitledTitle, closedAt: .now))
        if closedTabs.count > 20 { closedTabs.removeFirst() }

        let wasSelected = document.id == selectedID
        documents.remove(at: index)
        splitDidRemove(document.id)
        if find.isVisible, wasSelected { find.attach(nil) }
        document.stopAccessing()
        document.mirror?.detachMirror()
        document.mirror = nil
        document.editor = nil
        let id = document.id
        let store = store
        ioQueue.async { store.removeBuffer(id) }
        if wasSelected {
            selectedID = documents.isEmpty ? nil : documents[min(index, documents.count - 1)].id
        }
        scheduleSnapshot()
    }

    public var canReopenClosedTab: Bool { !closedTabs.isEmpty }

    /// Lists recently closed tabs, newest first, so Return brings back the last one.
    public func showClosedTabs() {
        guard canReopenClosedTab else { return }
        showPalette(.closedTabs)
    }

    func reopenClosedTab(_ id: UUID) {
        guard let index = closedTabs.firstIndex(where: { $0.id == id }) else { return }
        let closed = closedTabs.remove(at: index)
        let document = Document(id: UUID())
        document.encoding = closed.record.encoding
        document.lineEnding = closed.record.lineEnding
        document.indentation = closed.record.indentation
        document.languageChoice = LanguageChoice(recordValue: closed.record.language)
        document.pendingSelection = NSRange(location: closed.record.selectionLocation, length: closed.record.selectionLength)
        document.fileURL = closed.url
        document.bookmark = closed.record.bookmark
        document.fileModificationDate = closed.record.fileModificationDate
        if let url = closed.url { document.startAccessing(url) }
        if let text = closed.text {
            document.pendingText = text
            document.isDirty = closed.record.isDirty
            document.untitledTitle = closed.untitledTitle
        }
        insert(document)
        if closed.text == nil, let url = closed.url {
            Task { await load(document, from: url) }
        } else {
            markBufferDirty(document)
        }
        scheduleSnapshot()
    }

    // MARK: Editors

    /// The tab's editor, created on first use.
    public func editor(for document: Document) -> EditorController {
        if let editor = document.editor { return editor }
        let editor = EditorController(
            text: document.pendingText ?? "",
            lineIndex: document.pendingLineIndex,
            indentation: document.indentation,
            settings: settings.editor,
            selection: document.pendingSelection
        )
        document.pendingText = nil
        document.pendingLineIndex = nil
        editor.onTextChange = { [weak self, weak document] in
            guard let self, let document else { return }
            self.textDidChange(in: document)
        }
        editor.onSelectionChange = { [weak self] in self?.scheduleSnapshot() }
        editor.onOpenFiles = { [weak self] urls in self?.open(urls) }
        editor.onFocus = { [weak self, weak document] in
            guard let self, let document else { return }
            // With one tab in both panes, this editor is the left one; the right one is a mirror.
            if self.documentID(in: .left) == document.id { self.focus(.left) } else if self.documentID(in: .right) == document.id { self.focus(.right) }
        }
        document.editor = editor
        document.detectLanguage()
        editor.setLanguage(document.language)
        return editor
    }

    private func selectionDidChange() {
        palette = nil
        dropUnusedMirrors()
        guard selected != nil else {
            find.attach(nil)
            return
        }
        find.attach(selectedEditor)
        scheduleSnapshot()
    }

    func textDidChange(in document: Document) {
        if !document.isDirty { document.isDirty = true }
        document.refreshUntitledTitle()
        if document.fileURL == nil || document.detectedLanguage == nil, document.detectLanguage() {
            document.editor?.setLanguage(document.language)
        }
        markBufferDirty(document)
        if document.showsPreview { document.previewRevision += 1 }
        if document.id == selectedID, find.isVisible {
            find.textDidChange()
        }
    }

    private func applyEditorSettings() {
        let editorSettings = settings.editor
        for document in documents { document.editor?.apply(editorSettings) }
    }

    // MARK: Status bar changes

    public func setIndentation(_ indentation: Indentation, for document: Document) {
        document.indentation = indentation
        document.editor?.indentation = indentation
        scheduleSnapshot()
    }

    public func setLineEnding(_ lineEnding: LineEnding, for document: Document) {
        guard lineEnding != document.lineEnding else { return }
        document.lineEnding = lineEnding
        markEdited(document)
    }

    /// Changes the encoding used on the next save. Refuses encodings that would lose characters.
    public func setEncoding(_ encoding: TextEncoding, for document: Document) {
        guard encoding != document.encoding else { return }
        guard document.currentText.canBeConverted(to: encoding.encoding) else {
            presentMessage(Strings.Alert.encodingCannotRepresent(document.displayName, encoding.label),
                           detail: Strings.Alert.encodingUnchanged)
            return
        }
        document.encoding = encoding
        markEdited(document)
    }

    /// Switches a JSON or Markdown tab between its text and the rendered preview.
    public func togglePreview(_ document: Document) {
        guard document.previewKind != nil else { return }
        document.isPreviewing.toggle()
        if document.isPreviewing {
            document.previewRevision += 1
            if document.id == selectedID { find.hide() }
        } else if let editor = document.editor {
            DispatchQueue.main.async { editor.textView.window?.makeFirstResponder(editor.textView) }
        }
        scheduleSnapshot()
    }

    /// Leaves the preview with the cursor at `offset`, e.g. where JSON stops being valid.
    public func showInText(_ document: Document, at offset: Int) {
        if document.isPreviewing { togglePreview(document) }
        select(range: NSRange(location: offset, length: 0), in: document)
    }

    /// Shows a tab with `range` selected and scrolled into view.
    func select(range: NSRange, in document: Document) {
        select(document)
        if document.isPreviewing { togglePreview(document) }
        // The editor attaches to the window on the next pass.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let editor = self.editor(for: document)
            let length = (editor.textView.string as NSString).length
            let location = min(range.location, length)
            let selection = NSRange(location: location, length: min(range.length, length - location))
            editor.textView.setSelectedRange(selection)
            editor.reveal(selection)
            editor.textView.window?.makeFirstResponder(editor.textView)
        }
    }

    public func setLanguageChoice(_ choice: LanguageChoice, for document: Document) {
        document.languageChoice = choice
        document.editor?.setLanguage(document.language)
        scheduleSnapshot()
    }

    /// Re-detects after the file name or text changed wholesale (open, reload, Save As).
    func refreshLanguage(_ document: Document) {
        document.detectLanguage()
        document.editor?.setLanguage(document.language)
    }

    private func markEdited(_ document: Document) {
        document.isDirty = true
        markBufferDirty(document)
        scheduleSnapshot()
    }

    // MARK: Find and palette

    public func showFind(replace: Bool) {
        guard let document = selected else { return }
        if document.showsPreview { togglePreview(document) }
        find.show(replace: replace)
    }

    public func showPalette(_ mode: PaletteRequest.Mode, query: String = "") {
        palette = PaletteRequest(mode: mode, initialQuery: query)
    }

    public func dismissPalette() {
        palette = nil
        tabSearchCache = nil
        if let editor = selected?.editor { editor.textView.window?.makeFirstResponder(editor.textView) }
    }

    // MARK: Messages

    func presentMessage(_ message: String, detail: String? = nil) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = message
        if let detail { alert.informativeText = detail }
        alert.runModal()
    }
}

public struct PaletteRequest: Equatable {
    public enum Mode { case commands, tabs, line, closedTabs, findInTabs }
    public var mode: Mode
    public var initialQuery: String
    let token = UUID()
}

struct ClosedTab: Identifiable {
    let id = UUID()
    var record: TabRecord
    var url: URL?
    var text: String?
    var untitledTitle: String
    var closedAt: Date

    var title: String { url?.lastPathComponent ?? untitledTitle }
}
