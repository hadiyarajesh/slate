import AppKit
import SlateCore
import SlateResources

/// Plain-text NSTextView on TextKit 2 with editor behaviour: auto-indent, soft tabs and a
/// current-line highlight. Never touch `layoutManager` here: doing so switches the view to TextKit 1.
public final class EditorTextView: NSTextView {
    var indentation: Indentation = .default
    var highlightsCurrentLine = true
    private var lastHighlightRect: NSRect?
    /// Called when the view takes keyboard focus, so a split view knows which pane is active.
    var onFocus: (() -> Void)?
    /// Files dropped on the text open as tabs. Holding Option inserts their paths instead,
    /// which is what NSTextView does on its own.
    var onOpenFiles: (([URL]) -> Void)?

    // MARK: Dropped files

    private func droppedFiles(_ info: any NSDraggingInfo) -> [URL]? {
        guard onOpenFiles != nil, !NSEvent.modifierFlags.contains(.option) else { return nil }
        let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
        return urls?.isEmpty == false ? urls : nil
    }

    public override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        droppedFiles(sender) != nil ? .copy : super.draggingEntered(sender)
    }

    public override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        droppedFiles(sender) != nil ? .copy : super.draggingUpdated(sender)
    }

    public override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        guard let urls = droppedFiles(sender) else { return super.performDragOperation(sender) }
        onOpenFiles?(urls)
        return true
    }

    public override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { onFocus?() }
        return accepted
    }

    // MARK: Current line

    public override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        if highlightsCurrentLine, let lineRect = currentLineRect(), lineRect.intersects(rect) {
            Theme.currentLineHighlight.setFill()
            lineRect.intersection(rect).fill()
        }
        drawFindMatches(in: rect)
        drawBracketMatch(in: rect)
    }

    // MARK: Bracket matching

    /// The bracket beside the caret and its partner, outlined while the caret stays there.
    private var bracketRects: [NSRect] = []

    func setMatchedBrackets(_ positions: [Int]) {
        let newRects = positions.flatMap { rects(for: NSRange(location: $0, length: 1)) }
        guard newRects != bracketRects else { return }
        for old in bracketRects { setNeedsDisplay(old.insetBy(dx: -2, dy: -2)) }
        for new in newRects { setNeedsDisplay(new.insetBy(dx: -2, dy: -2)) }
        bracketRects = newRects
    }

    private func drawBracketMatch(in rect: NSRect) {
        for box in bracketRects where box.intersects(rect) {
            let path = NSBezierPath(roundedRect: box, xRadius: 2.5, yRadius: 2.5)
            Theme.bracketMatchFill.setFill()
            path.fill()
            Theme.bracketMatchStroke.setStroke()
            path.lineWidth = 1
            path.stroke()
        }
    }

    /// Boxes around a character range, in view coordinates.
    private func rects(for characters: NSRange) -> [NSRect] {
        guard let layoutManager = textLayoutManager, let content = layoutManager.textContentManager,
              let from = content.location(layoutManager.documentRange.location, offsetBy: characters.location),
              let to = content.location(from, offsetBy: characters.length),
              let range = NSTextRange(location: from, end: to)
        else { return [] }
        let origin = textContainerOrigin
        var result: [NSRect] = []
        layoutManager.enumerateTextSegments(in: range, type: .standard, options: []) { _, frame, _, _ in
            result.append(frame.offsetBy(dx: origin.x, dy: origin.y).insetBy(dx: -0.5, dy: 1))
            return true
        }
        return result
    }

    // MARK: Find matches

    /// Sorted by location. Drawn here rather than as TextKit 2 rendering attributes, which
    /// NSTextView doesn't reliably repaint.
    private var findMatches: [NSRange] = []
    private var currentFindMatch: NSRange?

    func setFindMatches(_ ranges: [NSRange], current: NSRange?) {
        guard ranges != findMatches || current != currentFindMatch else { return }
        findMatches = ranges
        currentFindMatch = current
        // Whole view, not just the visible rect: AppKit pre-draws text above and below the visible
        // area for smooth scrolling, and those cached parts would keep stale highlights.
        needsDisplay = true
    }

    private func drawFindMatches(in rect: NSRect) {
        guard !findMatches.isEmpty,
              let layoutManager = textLayoutManager,
              let content = layoutManager.textContentManager
        else { return }
        // Work out the visible characters from the rect being drawn. The viewport range can be
        // empty mid-layout (right after a scroll), which made every other Find Next draw nothing.
        let documentStart = layoutManager.documentRange.location
        let origin = textContainerOrigin
        let top = CGPoint(x: 0, y: max(0, rect.minY - origin.y))
        let bottom = CGPoint(x: 0, y: max(0, rect.maxY - origin.y))
        let visibleStart = layoutManager.textLayoutFragment(for: top)
            .map { content.offset(from: documentStart, to: $0.rangeInElement.location) } ?? 0
        let visibleEnd = layoutManager.textLayoutFragment(for: bottom)
            .map { content.offset(from: documentStart, to: $0.rangeInElement.endLocation) }
            ?? visibleStart + 20_000  // Not laid out yet: stay bounded so huge files don't lay out everything.

        // First match that ends at or after the viewport start.
        var low = 0, high = findMatches.count
        while low < high {
            let mid = (low + high) / 2
            if NSMaxRange(findMatches[mid]) < visibleStart { low = mid + 1 } else { high = mid }
        }

        let normal = Theme.findMatchFill
        let currentFill = Theme.findCurrentMatchFill
        let currentStroke = Theme.findCurrentMatchStroke
        for match in findMatches[low...] {
            if match.location > visibleEnd { break }
            guard let from = content.location(documentStart, offsetBy: match.location),
                  let to = content.location(from, offsetBy: match.length),
                  let range = NSTextRange(location: from, end: to)
            else { continue }
            let isCurrent = match == currentFindMatch
            layoutManager.enumerateTextSegments(in: range, type: .highlight, options: []) { _, frame, _, _ in
                let box = frame.offsetBy(dx: origin.x, dy: origin.y).insetBy(dx: -1.5, dy: 0.5)
                guard box.intersects(rect) else { return true }
                let path = NSBezierPath(roundedRect: box, xRadius: 3.5, yRadius: 3.5)
                if isCurrent {
                    currentFill.setFill()
                    path.fill()
                    currentStroke.setStroke()
                    path.lineWidth = 1.5
                    path.stroke()
                } else {
                    normal.setFill()
                    path.fill()
                }
                return true
            }
        }
    }

    func refreshCurrentLineHighlight() {
        let newRect = highlightsCurrentLine ? currentLineRect() : nil
        if let old = lastHighlightRect { setNeedsDisplay(old) }
        if let newRect { setNeedsDisplay(newRect) }
        lastHighlightRect = newRect
    }

    private func currentLineRect() -> NSRect? {
        let selection = selectedRange()
        guard selection.length == 0,
              let layoutManager = textLayoutManager,
              let content = layoutManager.textContentManager,
              let location = content.location(layoutManager.documentRange.location, offsetBy: selection.location),
              let fragment = layoutManager.textLayoutFragment(for: location)
        else { return nil }

        let fragmentStart = content.offset(from: layoutManager.documentRange.location, to: fragment.rangeInElement.location)
        let offsetInFragment = selection.location - fragmentStart
        let lines = fragment.textLineFragments
        guard !lines.isEmpty else { return nil }
        let line = lines.first { $0.characterRange.contains(offsetInFragment) } ?? lines.last!
        let frame = fragment.layoutFragmentFrame
        let y = frame.minY + line.typographicBounds.minY + textContainerOrigin.y
        return NSRect(x: 0, y: y, width: bounds.width, height: line.typographicBounds.height).integral
    }

    // MARK: Typing behaviour

    public override func insertNewline(_ sender: Any?) {
        let text = string as NSString
        let selection = selectedRange()
        let lineStart = text.lineRange(for: NSRange(location: selection.location, length: 0)).location
        let prefix = text.substring(with: NSRange(location: lineStart, length: selection.location - lineStart))
        let leading = prefix.prefix { $0 == " " || $0 == "\t" }
        insertText("\n" + leading, replacementRange: selection)
    }

    public override func insertTab(_ sender: Any?) {
        let text = string as NSString
        let selection = selectedRange()
        if selection.length > 0, text.substring(with: selection).contains("\n") {
            shiftLines(right: true)
            return
        }
        if indentation.usesTabs {
            super.insertTab(sender)
            return
        }
        let lineStart = text.lineRange(for: NSRange(location: selection.location, length: 0)).location
        let column = selection.location - lineStart
        let count = indentation.width - (column % indentation.width)
        insertText(String(repeating: " ", count: count), replacementRange: selection)
    }

    public override func insertBacktab(_ sender: Any?) {
        shiftLines(right: false)
    }

    // MARK: Undoable edits

    /// Replaces text as one undo step and optionally sets the selection afterwards.
    func replace(_ range: NSRange, with replacement: String, select newSelection: NSRange? = nil) {
        guard shouldChangeText(in: range, replacementString: replacement), let storage = textStorage else { return }
        storage.replaceCharacters(in: range, with: NSAttributedString(string: replacement, attributes: typingAttributes))
        didChangeText()
        if let newSelection {
            setSelectedRange(newSelection)
            scrollRangeToVisible(newSelection)
        }
    }

    /// Indents or outdents every line touched by the selection.
    func shiftLines(right: Bool) {
        let text = string as NSString
        let selection = selectedRange()
        let block = text.lineRange(for: selection)
        let lines = text.substring(with: block).components(separatedBy: "\n")
        var firstLineDelta = 0
        var shifted: [String] = []
        for (i, line) in lines.enumerated() {
            // The trailing empty piece after a final "\n" is not a line of the block.
            if i == lines.count - 1 && line.isEmpty && lines.count > 1 { shifted.append(line); continue }
            let newLine: String
            if right {
                newLine = indentation.unit + line
            } else if line.hasPrefix("\t") {
                newLine = String(line.dropFirst())
            } else {
                let spaces = line.prefix(while: { $0 == " " }).count
                newLine = String(line.dropFirst(min(spaces, indentation.width)))
            }
            if i == 0 { firstLineDelta = (newLine as NSString).length - (line as NSString).length }
            shifted.append(newLine)
        }
        let replacement = shifted.joined(separator: "\n")
        let newSelection: NSRange
        if selection.length == 0 {
            newSelection = NSRange(location: max(block.location, selection.location + firstLineDelta), length: 0)
        } else {
            let length = (replacement as NSString).length
            let trimmed = replacement.hasSuffix("\n") ? length - 1 : length
            newSelection = NSRange(location: block.location, length: trimmed)
        }
        replace(block, with: replacement, select: newSelection)
    }
}
