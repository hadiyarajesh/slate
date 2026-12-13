import AppKit
import EditorKit
import SwiftUI

/// Shows the selected tab's AppKit editor. Switching tabs swaps the hosted scroll view, so each
/// tab keeps its own text view, undo history and scroll position.
struct EditorHost: NSViewRepresentable {
    let workspace: Workspace
    let document: Document

    func makeNSView(context: Context) -> EditorContainerView {
        EditorContainerView()
    }

    func updateNSView(_ view: EditorContainerView, context: Context) {
        view.show(workspace.editor(for: document))
    }
}

final class EditorContainerView: NSView {
    private weak var current: EditorController?

    func show(_ editor: EditorController) {
        guard current !== editor else { return }
        current?.scrollView.removeFromSuperview()
        let scrollView = editor.scrollView
        scrollView.frame = bounds
        scrollView.autoresizingMask = [.width, .height]
        addSubview(scrollView)
        current = editor
        DispatchQueue.main.async { editor.didAttach() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let current, window != nil {
            DispatchQueue.main.async { current.didAttach() }
        }
    }
}
