import AppKit
import SlateCore
import SlateResources

/// Colors the text on screen by setting foreground colors in the text storage. The editor is plain
/// text: these attributes are never saved, copied or undone. Only lines that are on screen (or a
/// screen away) get colored, so opening or scrolling a long file stays cheap.
///
/// Multi-line constructs (block comments, code fences) need the state the previous line ended in.
/// `lineStates` keeps that for every line from the top down to the furthest line scanned; an edit
/// drops the states from its line on. Colors move with the text, so after an edit only the edited
/// lines are recolored, unless the edit changed how the line ends (say, it opened a comment), in
/// which case everything after it is.
///
/// TextKit 2 rendering attributes would avoid touching the storage, but NSTextView doesn't reliably
/// redraw lines whose rendering attributes change, so some lines kept stale colors.
final class SyntaxHighlighter {
    /// Files longer than this (UTF-16 units) stay plain.
    static let maxDocumentLength = 4_000_000
    /// Very long lines (minified JSON) are colored only up to here.
    static let maxLineLength = 5_000

    /// The language in effect: the one asked for, unless the text is too long to color.
    private(set) var language: SyntaxLanguage?
    private var requested: SyntaxLanguage?
    private var scanner: SyntaxScanner?
    private unowned let textView: NSTextView
    private let lineIndex: () -> LineIndex

    private var lineStates: [LineState] = []
    /// Characters whose colors are out of date.
    private var stale = IndexSet()
    /// After an edit: the last edited line and how it used to end, to tell whether later lines changed.
    private var pendingCheck: (line: Int, oldEndState: LineState?)?
    private var knownLineCount = 1
    /// Whether the storage holds colors that a switch to plain text has to clear.
    private var hasColors = false
    private var isColoring = false
    private var buffer: [UInt16] = []
    private var tokens: [SyntaxToken] = []

    init(textView: NSTextView, lineIndex: @escaping () -> LineIndex) {
        self.textView = textView
        self.lineIndex = lineIndex
        knownLineCount = lineIndex().lineCount
    }

    private var textStorage: NSTextStorage? { textView.textContentStorage?.textStorage }
    private var length: Int { textStorage?.length ?? 0 }

    func setLanguage(_ language: SyntaxLanguage?) {
        requested = language
        reset()
    }

    /// Starts over, e.g. after the whole text or the font was replaced.
    func reset() {
        let effective = length <= Self.maxDocumentLength ? requested : nil
        if effective != language {
            language = effective
            scanner = effective.map(SyntaxScanner.init)
        }
        lineStates = []
        pendingCheck = nil
        knownLineCount = lineIndex().lineCount
        if language == nil {
            stale = IndexSet()
            clearColors()
        } else {
            stale = IndexSet(integersIn: 0..<max(length, 1))
            refreshVisible()
        }
    }

    /// Called from the text storage delegate once the line index has been patched. TextKit is mid
    /// edit there, so this only records what changed; `refreshVisible` recolors afterwards.
    func noteEdit(at location: Int, changeInLength delta: Int, editedLength: Int) {
        guard !isColoring, language != nil || requested != nil else { return }
        let index = lineIndex()
        let first = index.line(at: location)
        let last = index.line(at: location + editedLength)
        let lineDelta = index.lineCount - knownLineCount
        knownLineCount = index.lineCount

        if pendingCheck != nil {
            // A second edit before the first was checked: recolor everything from here on.
            pendingCheck = (last, nil)
        } else {
            let oldLast = last - lineDelta
            pendingCheck = (last, oldLast >= 0 && oldLast < lineStates.count ? lineStates[oldLast] : nil)
        }
        if lineStates.count > first { lineStates.removeSubrange(first...) }

        stale.shift(startingAt: location, by: delta)
        let start = index.start(ofLine: first)
        let end = last + 1 < index.lineCount ? index.start(ofLine: last + 1) : length
        stale.insert(integersIn: start..<max(end, start + 1))
    }

    /// Colors stale lines that are on screen or about to be (AppKit draws ahead while scrolling).
    func refreshVisible() {
        if (language != nil) != (requested != nil && length <= Self.maxDocumentLength) { return reset() }
        guard let scanner, let storage = textStorage else { return }
        resolvePendingCheck(storage: storage)
        guard !stale.isEmpty else { return }

        let index = lineIndex()
        let visible = visibleCharacters()
        let due = stale.intersection(IndexSet(integersIn: visible))
        guard !due.isEmpty, let first = due.first, let last = due.last else { return }

        let firstLine = index.line(at: first)
        let lastLine = index.line(at: last)
        let base = Theme.editorText
        let string = storage.mutableString
        isColoring = true
        storage.beginEditing()
        var state = state(before: firstLine, index: index, string: string)
        for line in firstLine...lastLine {
            let start = index.start(ofLine: line)
            let fullEnd = line + 1 < index.lineCount ? index.start(ofLine: line + 1) : storage.length
            let length = min(max(0, fullEnd - start - (line + 1 < index.lineCount ? 1 : 0)), Self.maxLineLength)
            tokens.removeAll(keepingCapacity: true)
            state = scan(string, NSRange(location: start, length: length), state: state, scanner: scanner)
            if lineStates.count == line { lineStates.append(state) }
            guard fullEnd > start else { continue }
            storage.addAttribute(.foregroundColor, value: base, range: NSRange(location: start, length: fullEnd - start))
            for token in tokens {
                storage.addAttribute(.foregroundColor, value: Self.color(for: token.kind),
                                     range: NSRange(location: start + token.location, length: token.length))
            }
        }
        storage.endEditing()
        isColoring = false
        hasColors = true

        let doneStart = index.start(ofLine: firstLine)
        let doneEnd = lastLine + 1 < index.lineCount ? index.start(ofLine: lastLine + 1) : storage.length
        stale.remove(integersIn: doneStart..<max(doneEnd, doneStart + 1))
    }

    /// If the last edited line now ends differently (a comment or string opened or closed), every
    /// line after it may change color.
    private func resolvePendingCheck(storage: NSTextStorage) {
        guard let check = pendingCheck else { return }
        pendingCheck = nil
        let index = lineIndex()
        guard check.line + 1 < index.lineCount else { return }
        let newEnd = state(before: check.line + 1, index: index, string: storage.mutableString)
        if check.oldEndState != newEnd {
            let from = index.start(ofLine: check.line + 1)
            stale.insert(integersIn: from..<max(storage.length, from + 1))
        }
    }

    private func clearColors() {
        guard hasColors, let storage = textStorage, storage.length > 0 else { return }
        isColoring = true
        storage.beginEditing()
        storage.addAttribute(.foregroundColor, value: Theme.editorText, range: NSRange(location: 0, length: storage.length))
        storage.endEditing()
        isColoring = false
        hasColors = false
    }

    private func visibleCharacters() -> Range<Int> {
        guard let layoutManager = textView.textLayoutManager,
              let content = layoutManager.textContentManager,
              length > 0
        else { return 0..<0 }
        let rect = textView.visibleRect
        let origin = textView.textContainerOrigin
        let documentStart = layoutManager.documentRange.location
        let top = CGPoint(x: 0, y: max(0, rect.minY - rect.height - origin.y))
        let bottom = CGPoint(x: 0, y: max(0, rect.maxY + rect.height - origin.y))
        let first = layoutManager.textLayoutFragment(for: top)
            .map { content.offset(from: documentStart, to: $0.rangeInElement.location) } ?? 0
        // Not laid out yet (just opened): a generous first screen, bounded for huge files.
        let last = layoutManager.textLayoutFragment(for: bottom)
            .map { content.offset(from: documentStart, to: $0.rangeInElement.endLocation) } ?? (first + 30_000)
        let lower = min(first, length)
        return lower..<max(min(last, length), lower)
    }

    /// The state line `line` starts in, scanning (and remembering) any lines above it not yet seen.
    private func state(before line: Int, index: LineIndex, string: NSMutableString) -> LineState {
        guard line > 0, let scanner, language?.hasMultilineConstructs == true else { return 0 }
        while lineStates.count < line {
            let next = lineStates.count
            let state = next == 0 ? 0 : lineStates[next - 1]
            let start = index.start(ofLine: next)
            let end = next + 1 < index.lineCount ? index.start(ofLine: next + 1) - 1 : string.length
            tokens.removeAll(keepingCapacity: true)
            lineStates.append(scan(string, NSRange(location: start, length: min(max(0, end - start), Self.maxLineLength)), state: state, scanner: scanner))
        }
        return lineStates[line - 1]
    }

    private func scan(_ string: NSMutableString, _ range: NSRange, state: LineState, scanner: SyntaxScanner) -> LineState {
        guard range.location + range.length <= string.length else { return state }
        if range.length == 0 { return state }  // an empty line opens and closes nothing
        if buffer.count < range.length { buffer = [UInt16](repeating: 0, count: max(range.length, 256)) }
        return buffer.withUnsafeMutableBufferPointer { pointer in
            string.getCharacters(pointer.baseAddress!, range: range)
            return scanner.scan(UnsafeBufferPointer(rebasing: pointer[0..<range.length]), state: state, into: &tokens)
        }
    }

    static func color(for kind: TokenKind) -> NSColor {
        switch kind {
        case .keyword: Theme.Syntax.keyword
        case .type, .emphasis: Theme.Syntax.type
        case .string, .code: Theme.Syntax.string
        case .number: Theme.Syntax.number
        case .comment, .logDebug, .timestamp: Theme.Syntax.comment
        case .key, .logInfo, .link, .variable: Theme.Syntax.key
        case .tag, .heading: Theme.Syntax.tag
        case .attribute, .annotation: Theme.Syntax.attribute
        case .logError: Theme.Syntax.error
        case .logWarning: Theme.Syntax.warning
        }
    }
}

extension SyntaxLanguage {
    /// Languages whose lines never depend on earlier ones skip the top-down state scan.
    var hasMultilineConstructs: Bool { self != .yaml && self != .log }
}
