import AppKit
import EditorKit
import Observation
import SlateResources

/// Find and replace state for the selected tab. Searches run off the main thread on a text
/// snapshot, so typing in the find field stays smooth on large files.
@Observable
public final class FindModel {
    public var isVisible = false
    public var showsReplace = false
    public var query = "" { didSet { if query != oldValue { scheduleSearch(immediate: false) } } }
    public var replacement = ""
    public var matchCase = false { didSet { scheduleSearch(immediate: true) } }
    public var isRegex = false { didSet { scheduleSearch(immediate: true) } }
    public var wholeWord = false { didSet { scheduleSearch(immediate: true) } }

    public private(set) var matches: [NSRange] = []
    public private(set) var currentIndex: Int?
    @ObservationIgnored private var caretAtReveal: NSRange?
    public private(set) var errorMessage: String?
    public private(set) var isCapped = false
    /// Bumped to ask the find field to take focus.
    public private(set) var focusRequest = 0

    nonisolated static let matchLimit = 50_000

    @ObservationIgnored private weak var editor: EditorController?
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var generation = 0

    public init() {}

    public var statusText: String {
        if errorMessage != nil { return Strings.Find.invalidPattern }
        if query.isEmpty { return "" }
        if matches.isEmpty { return Strings.Find.noResults }
        let total = isCapped ? "\(matches.count.formatted())+" : matches.count.formatted()
        if let currentIndex { return Strings.Find.matchPosition(currentIndex + 1, total) }
        return total
    }

    public func attach(_ editor: EditorController?) {
        guard self.editor !== editor else { return }
        self.editor?.setHighlights([], current: nil)
        self.editor = editor
        if isVisible { scheduleSearch(immediate: true) } else { matches = []; currentIndex = nil }
    }

    public func show(replace: Bool) {
        if let editor {
            let selection = editor.selection
            if selection.length > 0, selection.length < 500 {
                let selected = (editor.text as NSString).substring(with: selection)
                if !selected.contains("\n") { query = selected }
            }
        }
        isVisible = true
        if replace { showsReplace = true }
        focusRequest += 1
        scheduleSearch(immediate: true)
    }

    public func useSelectionForFind() {
        guard let editor else { return }
        let selection = editor.selection
        guard selection.length > 0 else { return }
        query = (editor.text as NSString).substring(with: selection)
    }

    /// Closing find leaves the current match selected, so typing or copying acts on it.
    public func hide() {
        isVisible = false
        searchTask?.cancel()
        if let editor, let currentIndex, matches.indices.contains(currentIndex) {
            editor.selection = matches[currentIndex]
        }
        editor?.setHighlights([], current: nil)
        if let editor { editor.textView.window?.makeFirstResponder(editor.textView) }
    }

    /// Called by the workspace after the text changes, so highlights follow edits.
    public func textDidChange() {
        guard isVisible, !query.isEmpty else { return }
        scheduleSearch(immediate: false)
    }

    // MARK: Navigation

    public func next() { step(forward: true) }
    public func previous() { step(forward: false) }

    private func step(forward: Bool) {
        if !isVisible { isVisible = true }
        guard !matches.isEmpty, let editor else { return }
        let caret = editor.selection
        let index: Int
        // Step from the current match unless the user moved the caret since it was shown.
        if let currentIndex, matches.indices.contains(currentIndex), caret == caretAtReveal || matches[currentIndex] == caret {
            index = forward ? (currentIndex + 1) % matches.count : (currentIndex - 1 + matches.count) % matches.count
        } else if forward {
            index = matches.firstIndex { $0.location >= caret.upperBound } ?? 0
        } else {
            index = matches.lastIndex { $0.upperBound <= caret.location } ?? matches.count - 1
        }
        select(index)
    }

    private func select(_ index: Int) {
        currentIndex = index
        caretAtReveal = editor?.selection
        editor?.setHighlights(matches, current: matches[index])
        editor?.reveal(matches[index])
    }

    // MARK: Replace

    public func replaceCurrent() {
        guard let editor, let regex = try? makeRegex(), let currentIndex, matches.indices.contains(currentIndex) else { return }
        let range = matches[currentIndex]
        let text = editor.text
        guard let match = regex.firstMatch(in: text, options: [], range: range), match.range == range else { return }
        let replacementText = regex.replacementString(for: match, in: text, offset: 0, template: template)
        editor.replace(ranges: [range], with: [replacementText])
        // Re-search synchronously so the next match is ready right away.
        runSearch(regex: regex, text: editor.text, selectNear: range.location + (replacementText as NSString).length)
    }

    public func replaceAll() {
        guard let editor, let regex = try? makeRegex() else { return }
        let text = editor.text
        let found = regex.matches(in: text, options: [], range: NSRange(location: 0, length: (text as NSString).length))
        guard !found.isEmpty else { return }
        let replacements = found.map { regex.replacementString(for: $0, in: text, offset: 0, template: template) }
        editor.replace(ranges: found.map(\.range), with: replacements)
        runSearch(regex: regex, text: editor.text, selectNear: nil)
    }

    private var template: String {
        isRegex ? replacement : NSRegularExpression.escapedTemplate(for: replacement)
    }

    // MARK: Searching

    private func makeRegex() throws -> NSRegularExpression? {
        guard !query.isEmpty else { return nil }
        var pattern = isRegex ? query : NSRegularExpression.escapedPattern(for: query)
        if wholeWord { pattern = "\\b(?:\(pattern))\\b" }
        var options: NSRegularExpression.Options = [.anchorsMatchLines]
        if !matchCase { options.insert(.caseInsensitive) }
        return try NSRegularExpression(pattern: pattern, options: options)
    }

    private func scheduleSearch(immediate: Bool) {
        searchTask?.cancel()
        guard isVisible, let editor else { return }
        let regex: NSRegularExpression?
        do {
            regex = try makeRegex()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
            matches = []
            currentIndex = nil
            editor.setHighlights([], current: nil)
            return
        }
        guard let regex else {
            matches = []
            currentIndex = nil
            editor.setHighlights([], current: nil)
            return
        }
        generation += 1
        let generation = generation
        let text = editor.text
        let caret = editor.selection.location
        searchTask = Task { [weak self] in
            if !immediate { try? await Task.sleep(for: .milliseconds(120)) }
            guard !Task.isCancelled else { return }
            let (ranges, capped) = await Task.detached(priority: .userInitiated) {
                Self.findAll(regex: regex, in: text)
            }.value
            guard let self, !Task.isCancelled, generation == self.generation else { return }
            self.apply(ranges, capped: capped, caret: caret, reveal: immediate)
        }
    }

    private func runSearch(regex: NSRegularExpression, text: String, selectNear location: Int?) {
        let (ranges, capped) = Self.findAll(regex: regex, in: text)
        matches = ranges
        isCapped = capped
        if let location, let index = ranges.firstIndex(where: { $0.location >= location }) {
            select(index)
        } else {
            currentIndex = nil
            editor?.setHighlights(ranges, current: nil)
        }
    }

    private func apply(_ ranges: [NSRange], capped: Bool, caret: Int, reveal: Bool) {
        matches = ranges
        isCapped = capped
        guard !ranges.isEmpty else {
            currentIndex = nil
            editor?.setHighlights([], current: nil)
            return
        }
        let index = ranges.firstIndex { $0.location >= caret } ?? 0
        currentIndex = index
        caretAtReveal = editor?.selection
        editor?.setHighlights(ranges, current: ranges[index])
        if reveal || !query.isEmpty { editor?.textView.scrollRangeToVisible(ranges[index]) }
    }

    nonisolated private static func findAll(regex: NSRegularExpression, in text: String) -> ([NSRange], Bool) {
        var ranges: [NSRange] = []
        var capped = false
        let length = (text as NSString).length
        regex.enumerateMatches(in: text, options: [], range: NSRange(location: 0, length: length)) { result, _, stop in
            guard let range = result?.range, range.length > 0 else { return }
            ranges.append(range)
            if ranges.count >= matchLimit {
                capped = true
                stop.pointee = true
            }
        }
        return (ranges, capped)
    }
}
