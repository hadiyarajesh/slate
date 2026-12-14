import AppKit
import SlateCore
import SlateResources

/// Owns one tab's editing surface: scroll view, TextKit 2 text view, gutter and line index.
/// Each tab keeps its controller alive, so undo history, selection and scroll survive tab switches.
public final class EditorController: NSObject {
    public let scrollView: NSScrollView
    public let textView: EditorTextView
    public let cursor = CursorInfo()
    /// Files above this size (UTF-16 units) open with word wrap off, which keeps layout fast.
    public static let largeFileThreshold = 8_000_000
    public let isLargeFile: Bool

    public var onTextChange: (() -> Void)?
    public var onSelectionChange: (() -> Void)?

    public private(set) var lineIndex: LineIndex
    public private(set) var settings: EditorSettings
    public var indentation: Indentation {
        didSet { textView.indentation = indentation; applyParagraphStyle() }
    }

    private let contentStorage: NSTextContentStorage
    private var pendingSelection: NSRange?

    public init(text: String, lineIndex: LineIndex? = nil, indentation: Indentation, settings: EditorSettings, selection: NSRange = NSRange(location: 0, length: 0)) {
        let contentStorage = NSTextContentStorage()
        let layoutManager = NSTextLayoutManager()
        contentStorage.addTextLayoutManager(layoutManager)
        contentStorage.primaryTextLayoutManager = layoutManager
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        container.lineFragmentPadding = 6
        layoutManager.textContainer = container

        let textView = EditorTextView(frame: NSRect(x: 0, y: 0, width: 600, height: 400), textContainer: container)
        let scrollView = NSScrollView()

        self.contentStorage = contentStorage
        self.textView = textView
        self.scrollView = scrollView
        self.settings = settings
        self.indentation = indentation
        let nsText = text as NSString
        self.isLargeFile = nsText.length > Self.largeFileThreshold
        self.lineIndex = lineIndex ?? LineIndex(text: text)
        super.init()

        configure(textView: textView, scrollView: scrollView)
        textView.indentation = indentation
        textView.highlightsCurrentLine = settings.highlightCurrentLine
        textView.typingAttributes = baseAttributes()

        contentStorage.performEditingTransaction {
            contentStorage.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: baseAttributes()))
        }
        contentStorage.textStorage?.delegate = self

        let ruler = LineNumberRulerView(
            textView: textView, scrollView: scrollView,
            lineIndex: { [unowned self] in self.lineIndex },
            caretLine: { [unowned self] in self.cursor.line - 1 }
        )
        gutter = ruler
        scrollView.verticalRulerView = ruler
        scrollView.hasVerticalRuler = true
        scrollView.rulersVisible = settings.showLineNumbers

        highlighter = SyntaxHighlighter(textView: textView, lineIndex: { [unowned self] in self.lineIndex })

        applyWrap()
        let clamped = NSRange(location: min(selection.location, nsText.length), length: min(selection.length, max(0, nsText.length - selection.location)))
        textView.setSelectedRange(clamped)
        pendingSelection = clamped
        updateCursor()

        NotificationCenter.default.addObserver(self, selector: #selector(viewDidScroll), name: NSView.boundsDidChangeNotification, object: scrollView.contentView)
        scrollView.contentView.postsBoundsChangedNotifications = true
    }

    private var gutter: LineNumberRulerView?
    private var highlighter: SyntaxHighlighter?

    /// The language being colored, or nil for plain text (including files too long to color).
    public var language: SyntaxLanguage? { highlighter?.language }

    public func setLanguage(_ language: SyntaxLanguage?) {
        highlighter?.setLanguage(language)
    }

    private func configure(textView: EditorTextView, scrollView: NSScrollView) {
        textView.delegate = self
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.usesFindBar = false
        textView.isIncrementalSearchingEnabled = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        textView.isAutomaticTextCompletionEnabled = false
        textView.smartInsertDeleteEnabled = false
        textView.inlinePredictionType = .no
        textView.drawsBackground = true
        textView.backgroundColor = Theme.editorBackground
        textView.textColor = Theme.editorText
        textView.insertionPointColor = Theme.caret
        textView.textContainerInset = NSSize(width: 6, height: 10)
        textView.isVerticallyResizable = true
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.autoresizingMask = [.width]

        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = Theme.editorBackground
        scrollView.borderType = .noBorder
        scrollView.scrollerStyle = .overlay
    }

    // MARK: Attributes

    private func paragraphStyle() -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineHeightMultiple = 1.15
        let spaceWidth = (" " as NSString).size(withAttributes: [.font: settings.font]).width
        style.defaultTabInterval = spaceWidth * CGFloat(indentation.width)
        style.tabStops = []
        return style
    }

    private func baseAttributes() -> [NSAttributedString.Key: Any] {
        [.font: settings.font, .foregroundColor: Theme.editorText, .paragraphStyle: paragraphStyle()]
    }

    private func applyParagraphStyle() {
        let attributes = baseAttributes()
        textView.typingAttributes = attributes
        guard let storage = contentStorage.textStorage, storage.length > 0 else { return }
        contentStorage.performEditingTransaction {
            storage.addAttributes(attributes, range: NSRange(location: 0, length: storage.length))
        }
        highlighter?.reset()   // the base attributes include the plain text color
    }

    // MARK: Settings

    public func apply(_ newSettings: EditorSettings) {
        let old = settings
        settings = newSettings
        textView.highlightsCurrentLine = newSettings.highlightCurrentLine
        if old.fontSize != newSettings.fontSize {
            applyParagraphStyle()
            gutter?.updateThickness()
            gutter?.needsDisplay = true
        }
        if old.wrapLines != newSettings.wrapLines { applyWrap() }
        scrollView.rulersVisible = newSettings.showLineNumbers
        textView.needsDisplay = true
    }

    public var wrapsLines: Bool { settings.wrapLines && !isLargeFile }

    private func applyWrap() {
        guard let container = textView.textContainer else { return }
        if wrapsLines {
            scrollView.hasHorizontalScroller = false
            textView.isHorizontallyResizable = false
            textView.autoresizingMask = [.width]
            container.widthTracksTextView = true
            let width = scrollView.contentSize.width
            if width > 0 {
                textView.setFrameSize(NSSize(width: width, height: textView.frame.height))
                container.size = NSSize(width: width, height: CGFloat.greatestFiniteMagnitude)
            }
        } else {
            scrollView.hasHorizontalScroller = true
            textView.isHorizontallyResizable = true
            textView.autoresizingMask = []
            container.widthTracksTextView = false
            container.size = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        }
    }

    // MARK: Text access

    public var text: String { textView.string }

    public var selection: NSRange {
        get { textView.selectedRange() }
        set { textView.setSelectedRange(newValue); textView.scrollRangeToVisible(newValue) }
    }

    /// Replaces the whole text, e.g. after reloading from disk. Not undoable by design. Pass the
    /// line index when it was already built off the main thread.
    public func replaceAllText(_ text: String, lineIndex newIndex: LineIndex? = nil) {
        let selection = textView.selectedRange()
        contentStorage.textStorage?.delegate = nil
        contentStorage.performEditingTransaction {
            contentStorage.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: baseAttributes()))
        }
        contentStorage.textStorage?.delegate = self
        lineIndex = newIndex ?? LineIndex(text: text)
        textView.undoManager?.removeAllActions(withTarget: textView)
        highlighter?.reset()
        let length = (text as NSString).length
        textView.setSelectedRange(NSRange(location: min(selection.location, length), length: 0))
        gutter?.updateThickness()
        gutter?.needsDisplay = true
        updateCursor()
    }

    /// Call once the view is in a window: scrolls the restored selection into view and focuses the text.
    public func didAttach() {
        applyWrap()
        if let pending = pendingSelection {
            textView.scrollRangeToVisible(pending)
            pendingSelection = nil
        }
        textView.window?.makeFirstResponder(textView)
        gutter?.needsDisplay = true
    }

    // MARK: Find support

    public func setHighlights(_ ranges: [NSRange], current: NSRange?) {
        textView.setFindMatches(ranges, current: current)
    }

    /// Scrolls a find match into view without selecting it, so the selection color doesn't hide
    /// the current-match highlight while the find bar is open.
    public func reveal(_ range: NSRange) {
        guard let layoutManager = textView.textLayoutManager,
              let start = contentStorage.location(contentStorage.documentRange.location, offsetBy: range.location),
              let end = contentStorage.location(start, offsetBy: range.length),
              let textRange = NSTextRange(location: start, end: end)
        else { textView.scrollRangeToVisible(range); return }
        layoutManager.ensureLayout(for: textRange)
        var segment: CGRect?
        layoutManager.enumerateTextSegments(in: textRange, type: .standard, options: []) { _, frame, _, _ in
            segment = frame
            return false
        }
        guard let segment else { textView.scrollRangeToVisible(range); return }
        let frame = segment.offsetBy(dx: textView.textContainerOrigin.x, dy: textView.textContainerOrigin.y)
        let visible = textView.visibleRect
        let margin: CGFloat = 40
        let fitsVertically = frame.minY >= visible.minY + margin && frame.maxY <= visible.maxY - margin
        let fitsHorizontally = frame.minX >= visible.minX && frame.maxX <= visible.maxX - 20
        guard !(fitsVertically && fitsHorizontally) else { return }
        // Off screen: bring it to the middle rather than leaving it pinned to an edge.
        let y = fitsVertically ? visible.minY : max(0, frame.midY - visible.height / 2)
        let x = fitsHorizontally ? visible.minX : max(0, frame.minX - visible.width / 3)
        textView.scroll(NSPoint(x: x, y: y))
    }

    /// Replaces several ranges as a single undo step. Ranges must not overlap.
    public func replace(ranges: [NSRange], with replacements: [String]) {
        guard !ranges.isEmpty, ranges.count == replacements.count, let storage = textView.textStorage else { return }
        let values = ranges.map { NSValue(range: $0) }
        guard textView.shouldChangeText(inRanges: values, replacementStrings: replacements) else { return }
        storage.beginEditing()
        for (range, replacement) in zip(ranges, replacements).sorted(by: { $0.0.location > $1.0.location }) {
            storage.replaceCharacters(in: range, with: NSAttributedString(string: replacement, attributes: baseAttributes()))
        }
        storage.endEditing()
        textView.didChangeText()
    }

    // MARK: Line commands

    public func goToLine(_ number: Int) {
        let line = min(max(1, number), lineIndex.lineCount) - 1
        let range = NSRange(location: lineIndex.start(ofLine: line), length: 0)
        textView.setSelectedRange(range)
        textView.scrollRangeToVisible(range)
        textView.window?.makeFirstResponder(textView)
    }

    public func duplicateLines() {
        let text = textView.string as NSString
        let selection = textView.selectedRange()
        if selection.length > 0 {
            let copied = text.substring(with: selection)
            textView.replace(NSRange(location: selection.upperBound, length: 0), with: copied,
                             select: NSRange(location: selection.upperBound, length: selection.length))
            return
        }
        let block = text.lineRange(for: selection)
        var line = text.substring(with: block)
        if !line.hasSuffix("\n") { line = "\n" + line }
        let insertAt = block.upperBound
        textView.replace(NSRange(location: insertAt, length: 0), with: line,
                         select: NSRange(location: selection.location + (line as NSString).length, length: 0))
    }

    public func deleteLines() {
        let text = textView.string as NSString
        var block = text.lineRange(for: textView.selectedRange())
        // On the last line (no trailing newline), also remove the break before it.
        if block.upperBound == text.length, block.location > 0, !text.substring(with: block).hasSuffix("\n") {
            block = NSRange(location: block.location - 1, length: block.length + 1)
        }
        textView.replace(block, with: "", select: NSRange(location: min(block.location, text.length - block.length), length: 0))
    }

    public func moveLines(up: Bool) {
        let text = textView.string as NSString
        let selection = textView.selectedRange()
        let block = text.lineRange(for: selection)
        func withBreak(_ s: String) -> String { s.hasSuffix("\n") ? s : s + "\n" }

        if up {
            guard block.location > 0 else { return }
            let previous = text.lineRange(for: NSRange(location: block.location - 1, length: 0))
            let combined = NSRange(location: previous.location, length: previous.length + block.length)
            var joined = withBreak(text.substring(with: block)) + withBreak(text.substring(with: previous))
            if !text.substring(with: combined).hasSuffix("\n") { joined.removeLast() }
            textView.replace(combined, with: joined,
                             select: NSRange(location: selection.location - previous.length, length: selection.length))
        } else {
            guard block.upperBound < text.length else { return }
            let next = text.lineRange(for: NSRange(location: block.upperBound, length: 0))
            let combined = NSRange(location: block.location, length: block.length + next.length)
            let nextText = withBreak(text.substring(with: next))
            var joined = nextText + withBreak(text.substring(with: block))
            if !text.substring(with: combined).hasSuffix("\n") { joined.removeLast() }
            textView.replace(combined, with: joined,
                             select: NSRange(location: selection.location + (nextText as NSString).length, length: selection.length))
        }
    }

    public func shiftLines(right: Bool) { textView.shiftLines(right: right) }

    // MARK: Text tools

    /// Runs a text tool on the selection, or on the whole tab when nothing is selected, as one undo
    /// step. When JSON is invalid, nothing changes and the cursor moves to the problem.
    public func apply(_ transform: TextTransform, indent: String) throws(TextTransform.Failure) {
        let text = textView.string as NSString
        let selection = textView.selectedRange()
        var range = selection.length > 0 ? selection : NSRange(location: 0, length: text.length)
        if transform.worksOnWholeLines, selection.length > 0 {
            range = text.lineRange(for: selection)
        }
        let original = text.substring(with: range)
        let result: String
        do {
            result = try transform.apply(to: original, indent: indent)
        } catch {
            if let offset = error.offset {
                let caret = NSRange(location: range.location + min(offset, range.length), length: 0)
                textView.setSelectedRange(caret)
                reveal(caret)
            }
            throw error
        }
        guard result != original else { return }
        let length = (result as NSString).length
        let newSelection = selection.length > 0
            ? NSRange(location: range.location, length: length)
            : NSRange(location: min(selection.location, length), length: 0)
        textView.replace(range, with: result, select: newSelection)
    }

    // MARK: Cursor

    private func updateCursor() {
        let selection = textView.selectedRange()
        let text = textView.string as NSString
        let line = lineIndex.line(at: selection.location)
        let lineStart = lineIndex.start(ofLine: line)
        // Column counts a tab as reaching the next tab stop, like the status bar of most editors.
        var column = 0
        let prefixLength = min(selection.location - lineStart, 10_000)
        if prefixLength > 0 {
            let prefix = text.substring(with: NSRange(location: selection.location - prefixLength, length: prefixLength))
            for character in prefix {
                column = character == "\t" ? (column / indentation.width + 1) * indentation.width : column + 1
            }
        }
        cursor.line = line + 1
        cursor.column = column + 1
        cursor.selectedCharacters = selection.length
        cursor.selectedLines = selection.length > 0 ? lineIndex.line(at: max(selection.location, selection.upperBound - 1)) - line + 1 : 0
    }

    @objc private func viewDidScroll(_ note: Notification) {
        highlighter?.refreshVisible()
        gutter?.needsDisplay = true
    }
}

extension EditorController: NSTextViewDelegate {
    public func textDidChange(_ notification: Notification) {
        highlighter?.refreshVisible()
        gutter?.updateThickness()
        gutter?.needsDisplay = true
        updateCursor()
        onTextChange?()
    }

    public func textViewDidChangeSelection(_ notification: Notification) {
        updateCursor()
        textView.refreshCurrentLineHighlight()
        gutter?.needsDisplay = true
        onSelectionChange?()
    }
}

extension EditorController: @MainActor NSTextStorageDelegate {
    public func textStorage(_ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions, range editedRange: NSRange, changeInLength delta: Int) {
        guard editedMask.contains(.editedCharacters) else { return }
        let text = textStorage.string as NSString
        var breaks: [Int] = []
        var location = editedRange.location
        while location < editedRange.upperBound {
            let found = text.range(of: "\n", options: .literal, range: NSRange(location: location, length: editedRange.upperBound - location))
            if found.location == NSNotFound { break }
            breaks.append(found.location)
            location = found.location + 1
        }
        lineIndex.applyEdit(location: editedRange.location, oldLength: editedRange.length - delta, newLength: editedRange.length, newBreaks: breaks)
        highlighter?.noteEdit(at: editedRange.location, changeInLength: delta, editedLength: editedRange.length)
    }
}
