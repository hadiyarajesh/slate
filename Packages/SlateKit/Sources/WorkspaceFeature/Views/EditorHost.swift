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

    // When a split pane switches to a preview, SwiftUI can update the outgoing editor host one last
    // time, which pulls the shared editor back into it just before it leaves the window. The pane
    // that should show the editor then sits empty, so it takes the editor back once it's orphaned.
    override func willRemoveSubview(_ subview: NSView) {
        super.willRemoveSubview(subview)
        // Out of the window (which includes being deallocated, when no weak reference can be made)
        // this pane has nothing to reclaim.
        guard window != nil, subview === current?.scrollView else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, let current = self.current, self.window != nil,
                  current.scrollView.window == nil else { return }
            #if DEBUG
            NSLog("DEBUGSTEP editor reclaimed by its pane")
            #endif
            self.show(current)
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
