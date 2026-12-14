import AppKit
import EditorKit

/// Two panes side by side. The focused pane's tab is always `selectedID`, so find, the status bar
/// and every command act on the pane you're in; `SplitState` remembers the other pane's tab.
public struct SplitState: Equatable, Sendable {
    /// The tab in the pane without focus.
    public var otherID: Document.ID
    /// Whether the focused pane is the right one.
    public var focusIsRight: Bool
}

public enum Pane: Sendable { case left, right }

extension Workspace {
    public var isSplit: Bool { split != nil }

    /// The tab shown in a pane (with no split, the left pane is the only one).
    public func documentID(in pane: Pane) -> Document.ID? {
        guard let split else { return pane == .left ? selectedID : nil }
        return (pane == .right) == split.focusIsRight ? selectedID : split.otherID
    }

    public func document(in pane: Pane) -> Document? {
        documentID(in: pane).flatMap { id in documents.first { $0.id == id } }
    }

    public var focusedPane: Pane { split?.focusIsRight == true ? .right : .left }

    /// The editor showing a pane. When both panes show the same tab, the right pane gets a second
    /// view of the same text.
    public func editor(in pane: Pane) -> EditorController? {
        guard let document = document(in: pane) else { return nil }
        if pane == .right, documentID(in: .left) == document.id { return mirror(for: document) }
        return editor(for: document)
    }

    /// Splits the window, showing the current tab in both panes with the right one focused.
    public func openSplit() {
        guard let selectedID, split == nil else { return }
        split = SplitState(otherID: selectedID, focusIsRight: true)
        paneFocusDidChange()
        scheduleSnapshot()
    }

    /// Back to one pane, keeping the tab you're in.
    public func closeSplit() {
        guard split != nil else { return }
        split = nil
        dropUnusedMirrors()
        paneFocusDidChange()
        scheduleSnapshot()
    }

    public func toggleSplit() {
        if isSplit { closeSplit() } else { openSplit() }
    }

    /// Moves focus to a pane, e.g. when its text view is clicked.
    public func focus(_ pane: Pane) {
        guard var split, (pane == .right) != split.focusIsRight else { return }
        let focusedID = selectedID
        split.focusIsRight = pane == .right
        let otherID = split.otherID
        if let focusedID { split.otherID = focusedID }
        self.split = split
        // Same tab in both panes: selectedID doesn't change, so update find and focus here.
        if selectedID == otherID { paneFocusDidChange() } else { selectedID = otherID }
    }

    public func focusOtherPane() {
        focus(focusedPane == .left ? .right : .left)
    }

    /// Points find at the focused pane's editor and gives it keyboard focus.
    func paneFocusDidChange() {
        dropUnusedMirrors()
        guard let editor = selectedEditor else { return }
        if find.isVisible { find.attach(editor) }
        // Look the editor up again once views have updated: the tab may have changed meanwhile,
        // and focusing an editor that moved to the other pane would flip focus back.
        DispatchQueue.main.async { [weak self] in
            guard let editor = self?.selectedEditor, let window = editor.textView.window else { return }
            if window.firstResponder !== editor.textView { window.makeFirstResponder(editor.textView) }
        }
    }

    /// A tab closed: a split showing it in the other pane goes back to one pane.
    func splitDidRemove(_ id: Document.ID) {
        guard let split, split.otherID == id else { return }
        self.split = nil
        dropUnusedMirrors()
    }

    func mirror(for document: Document) -> EditorController {
        if let mirror = document.mirror { return mirror }
        let mirror = editor(for: document).makeMirror()
        mirror.onFocus = { [weak self] in self?.focus(.right) }
        mirror.onSelectionChange = { [weak self] in self?.scheduleSnapshot() }
        document.mirror = mirror
        return mirror
    }

    /// Mirrors exist only while one tab fills both panes.
    func dropUnusedMirrors() {
        let shared = split != nil && documentID(in: .left) == documentID(in: .right) ? documentID(in: .left) : nil
        for document in documents where document.mirror != nil && document.id != shared {
            document.mirror?.detachMirror()
            document.mirror = nil
        }
    }
}
