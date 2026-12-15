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
    /// Opens files dropped on the text as tabs.
    public var onOpenFiles: (([URL]) -> Void)? {
        didSet { textView.onOpenFiles = onOpenFiles }
    }
    /// Called when this editor's text view takes keyboard focus.
    public var onFocus: (() -> Void)? {
        didSet { textView.onFocus = onFocus }
    }

    /// For a mirror: the editor that owns the text. Nil for an editor that owns its text.
    public private(set) weak var source: EditorController?
    /// Second views of the same text (the other side of a split), kept in step by this editor.
    private let mirrors = NSHashTable<EditorController>.weakObjects()

    public private(set) var lineIndex: LineIndex
    public private(set) var settings: EditorSettings
    public var indentation: Indentation {
        didSet {
            textView.indentation = indentation
            applyParagraphStyle()
            for mirror in mirrors.allObjects { mirror.indentation = indentation }
        }
    }

    private let contentStorage: NSTextContentStorage
    private var pendingSelection: NSRange?

    public convenience init(text: String, lineIndex: LineIndex? = nil, indentation: Indentation, settings: EditorSettings, selection: NSRange = NSRange(location: 0, length: 0)) {
        self.init(contentStorage: NSTextContentStorage(), source: nil, text: text, lineIndex: lineIndex,
                  indentation: indentation, settings: settings, selection: selection)
    }

    /// A second view of this editor's text, e.g. for the other side of a split. It has its own
    /// selection, scroll position and gutter; edits in either show in both.
    public func makeMirror() -> EditorController {
        let mirror = EditorController(contentStorage: contentStorage, source: self, text: nil, lineIndex: lineIndex,
                                      indentation: indentation, settings: settings, selection: textView.selectedRange())
        mirror.onTextChange = onTextChange
        mirror.onOpenFiles = onOpenFiles
        mirror.setLanguage(language)
        mirrors.add(mirror)
        return mirror
    }

    /// Takes a mirror off the shared text, so its layout stops following every edit.
    public func detachMirror() {
        guard let source else { return }
        source.mirrors.remove(self)
        if let layoutManager = textView.textLayoutManager { contentStorage.removeTextLayoutManager(layoutManager) }
        self.source = nil
    }

    /// With `text: nil` the editor shows `contentStorage` as it is (a mirror); otherwise it fills it.
    private init(contentStorage: NSTextContentStorage, source: EditorController?, text: String?, lineIndex: LineIndex?,
                 indentation: Indentation, settings: EditorSettings, selection: NSRange) {
        let layoutManager = NSTextLayoutManager()
        if source == nil {
            contentStorage.addTextLayoutManager(layoutManager)
            contentStorage.primaryTextLayoutManager = layoutManager
        }
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        container.lineFragmentPadding = 6
        layoutManager.textContainer = container

        let textView = EditorTextView(frame: NSRect(x: 0, y: 0, width: 600, height: 400), textContainer: container)
        let scrollView = NSScrollView()

        self.contentStorage = contentStorage
        self.source = source
        self.textView = textView
        self.scrollView = scrollView
        self.settings = settings
        self.indentation = indentation
        let length = text.map { ($0 as NSString).length } ?? contentStorage.textStorage?.length ?? 0
        self.isLargeFile = length > Self.largeFileThreshold
        self.lineIndex = lineIndex ?? LineIndex(text: text ?? "")
        super.init()

        configure(textView: textView, scrollView: scrollView)
        textView.indentation = indentation
        textView.highlightsCurrentLine = settings.highlightCurrentLine
        textView.typingAttributes = baseAttributes()
        // A mirror joins the shared text only now: setting up a text view (its text color, plain
        // text mode) restyles all the text it shows, which would wipe the syntax colors.
        if source != nil { contentStorage.addTextLayoutManager(layoutManager) }

        if let text {
            contentStorage.performEditingTransaction {
                contentStorage.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: baseAttributes()))
            }
            contentStorage.textStorage?.delegate = self
        }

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
        let clamped = NSRange(location: min(selection.location, length), length: min(selection.length, max(0, length - selection.location)))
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
        for mirror in mirrors.allObjects { mirror.setLanguage(language) }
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
        // The text's attributes are shared; the editor that owns it restyles it once.
        guard source == nil else { highlighter?.reset(); return }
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
        if old.themes != newSettings.themes { redrawColors() }
        scrollView.rulersVisible = newSettings.showLineNumbers
        if wrapsLines { rewrapAfterRetile() }
        textView.needsDisplay = true
        for mirror in mirrors.allObjects { mirror.apply(newSettings) }
    }

    public var wrapsLines: Bool { settings.wrapLines && !isLargeFile }

    /// The theme's colors are resolved when drawn, so a new theme only needs everything redrawn.
    private func redrawColors() {
        scrollView.needsDisplay = true
        scrollView.contentView.needsDisplay = true
        gutter?.needsDisplay = true
        textView.needsDisplay = true
    }

    private var lastContainerWidth: CGFloat = 0
    private var pendingAnchor: (offset: Int, delta: CGFloat)?

    /// Call just before the editor's container changes size. The text view follows the scroll
    /// view's width on its own and reflows at once, so the line at the top must be read first.
    public func containerWillResize() {
        if wrapsLines, pendingAnchor == nil { pendingAnchor = topAnchor() }
    }

    /// The paragraph at the top of the view, and how far its top sits from the view's top.
    private func topAnchor() -> (offset: Int, delta: CGFloat)? {
        guard let layoutManager = textView.textLayoutManager, let content = layoutManager.textContentManager else { return nil }
        let top = textView.visibleRect.minY - textView.textContainerOrigin.y
        guard top > 0, let fragment = layoutManager.textLayoutFragment(for: CGPoint(x: 0, y: top)) else { return nil }
        let offset = content.offset(from: layoutManager.documentRange.location, to: fragment.rangeInElement.location)
        return (offset, fragment.layoutFragmentFrame.minY - top)
    }

    private func restore(_ anchor: (offset: Int, delta: CGFloat)) {
        guard let layoutManager = textView.textLayoutManager, let content = layoutManager.textContentManager,
              let location = content.location(layoutManager.documentRange.location, offsetBy: anchor.offset)
        else { return }
        // This runs on every frame of a sidebar animation. Near the top, lay out the text above for
        // exact positions; further down, TextKit's estimate for the paragraph is what it draws at.
        if anchor.offset < 50_000, let above = NSTextRange(location: layoutManager.documentRange.location, end: location) {
            layoutManager.ensureLayout(for: above)
        }
        guard let fragment = layoutManager.textLayoutFragment(for: location) else { return }
        let target = fragment.layoutFragmentFrame.minY - anchor.delta + textView.textContainerOrigin.y
        let clip = scrollView.contentView
        let shift = target - textView.visibleRect.minY
        guard abs(shift) > 0.5 else { return }
        clip.scroll(to: NSPoint(x: clip.bounds.minX, y: clip.bounds.minY + shift))
        scrollView.reflectScrolledClipView(clip)
    }

    /// The gutter's width decides the text's; wait for the scroll view to place the gutter.
    private func rewrapAfterRetile() {
        DispatchQueue.main.async { [weak self] in self?.applyWrap() }
    }

    /// Call when the editor's container changes size (e.g. a split pane is dragged), so wrapped
    /// lines fit the new width.
    public func containerDidResize() {
        let width = scrollView.frame.width
        let anchor = pendingAnchor
        pendingAnchor = nil
        if width != lastContainerWidth {
            lastContainerWidth = width
            if wrapsLines {
                // Rewrapping changes every line's height. Keep the paragraph at the top where it
                // was, or the view lands on other text whenever the sidebar opens or closes.
                applyWrap()
                if let anchor { restore(anchor) }
            }
        }
        highlighter?.refreshVisible()
        updateBracketMatch()
    }

    private func applyWrap() {
        guard let container = textView.textContainer else { return }
        if wrapsLines {
            scrollView.hasHorizontalScroller = false
            textView.isHorizontallyResizable = false
            textView.autoresizingMask = [.width]
            container.widthTracksTextView = true
            // The line-number ruler overlaps the clip view, which insets its content instead.
            let insets = scrollView.contentView.contentInsets
            let width = scrollView.contentSize.width - insets.left - insets.right
            if width > 0 {
                textView.setFrameSize(NSSize(width: width, height: textView.frame.height))
                // The container sits inside the text view's inset, as width tracking would place it.
                let containerWidth = max(0, width - textView.textContainerInset.width * 2)
                container.size = NSSize(width: containerWidth, height: CGFloat.greatestFiniteMagnitude)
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
        for mirror in mirrors.allObjects {
            mirror.lineIndex = lineIndex
            mirror.highlighter?.reset()
            mirror.refreshAfterEdit()
        }
        let length = (text as NSString).length
        textView.setSelectedRange(NSRange(location: min(selection.location, length), length: 0))
        gutter?.updateThickness()
        gutter?.needsDisplay = true
        if wrapsLines { rewrapAfterRetile() }
        updateCursor()
    }

    /// Call once the view is in a window: scrolls the restored selection into view and focuses the text.
    /// Call once the view is in a window. `takeFocus` is false for the unfocused pane of a split.
    public func didAttach(takeFocus: Bool = true) {
        applyWrap()
        if let pending = pendingSelection {
            textView.scrollRangeToVisible(pending)
            pendingSelection = nil
        }
        if takeFocus { textView.window?.makeFirstResponder(textView) }
        highlighter?.refreshVisible()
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

    private func updateBracketMatch() {
        let selection = textView.selectedRange()
        guard selection.length == 0, let storage = textView.textStorage,
              let match = BracketMatcher.match(in: storage.mutableString, caret: selection.location)
        else {
            textView.setMatchedBrackets([])
            return
        }
        textView.setMatchedBrackets([match.bracket, match.partner])
    }

    @objc private func viewDidScroll(_ note: Notification) {
        highlighter?.refreshVisible()
        gutter?.needsDisplay = true
    }
}

extension EditorController: NSTextViewDelegate {
    public func textDidChange(_ notification: Notification) {
        refreshAfterEdit()
        // The other views of this text changed too.
        let owner = source ?? self
        for editor in [owner] + owner.mirrors.allObjects where editor !== self { editor.refreshAfterEdit() }
        onTextChange?()
    }

    private func refreshAfterEdit() {
        highlighter?.refreshVisible()
        let thickness = gutter?.ruleThickness
        gutter?.updateThickness()
        // A wider gutter (line 100, 1,000…) narrows the text; let the scroll view retile first.
        if wrapsLines, gutter?.ruleThickness != thickness { rewrapAfterRetile() }
        updateBracketMatch()
        gutter?.needsDisplay = true
        updateCursor()
    }

    public func textViewDidChangeSelection(_ notification: Notification) {
        updateCursor()
        updateBracketMatch()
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
        for mirror in mirrors.allObjects {
            mirror.lineIndex = lineIndex
            mirror.highlighter?.noteEdit(at: editedRange.location, changeInLength: delta, editedLength: editedRange.length)
        }
    }
}
