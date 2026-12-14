import AppKit
import EditorKit
import SwiftUI

/// Shows a tab's AppKit editor. Switching tabs swaps the hosted scroll view, so each tab keeps
/// its own text view, undo history and scroll position.
struct EditorHost: NSViewRepresentable {
    let editor: EditorController
    /// Only the focused pane's editor takes keyboard focus when it appears.
    var isFocused = true

    func makeNSView(context: Context) -> EditorContainerView {
        EditorContainerView()
    }

    func updateNSView(_ view: EditorContainerView, context: Context) {
        view.isFocused = isFocused
        view.show(editor)
    }
}

final class EditorContainerView: NSView {
    private weak var current: EditorController?
    var isFocused = true

    func show(_ editor: EditorController) {
        let scrollView = editor.scrollView
        guard current !== editor || scrollView.superview !== self else { return }
        // An editor can move between panes of a split; only take down views this container holds.
        for view in subviews where view !== scrollView { view.removeFromSuperview() }
        scrollView.frame = bounds
        scrollView.autoresizingMask = [.width, .height]
        addSubview(scrollView)
        current = editor
        let takeFocus = isFocused
        DispatchQueue.main.async { [weak self] in
            editor.didAttach(takeFocus: takeFocus)
            if let self, self.bounds.width > 0 { editor.containerDidResize() }
        }
    }

    // A new pane's container starts at zero size, and SwiftUI resizes it without a layout pass,
    // so the scroll view follows every size change here. The editor rewraps when the width
    // changes and keeps its top line when only the height (and the toolbar inset) does.
    override func setFrameSize(_ newSize: NSSize) {
        let isShowing = current?.scrollView.superview === self
        if isShowing, newSize.width != frame.width { current?.containerWillResize() }
        super.setFrameSize(newSize)
        guard let current, isShowing else { return }
        current.scrollView.frame = bounds
        if bounds.width > 0, bounds.height > 0 { current.containerDidResize() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let current, window != nil {
            let takeFocus = isFocused
            DispatchQueue.main.async { current.didAttach(takeFocus: takeFocus) }
        }
    }
}
