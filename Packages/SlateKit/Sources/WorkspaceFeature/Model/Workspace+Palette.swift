import AppKit
import EditorKit
import PaletteFeature
import SlateCore
import SlateResources

extension Workspace {
    /// Items for the palette. Tab mode lists tabs (and `:123` jumps to a line); command mode lists
    /// commands first, then tabs.
    func paletteItems(mode: PaletteRequest.Mode, query: String) -> [PaletteItem] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if mode == .line || trimmed.hasPrefix(":") {
            let digits = trimmed.hasPrefix(":") ? String(trimmed.dropFirst()) : trimmed
            guard let number = Int(digits.trimmingCharacters(in: .whitespaces)), let editor = selectedEditor else { return [] }
            return [PaletteItem(id: "goto", title: Strings.Palette.goToLineTitle(number), subtitle: Strings.Palette.lineCount(editor.lineIndex.lineCount.formatted()), section: Strings.Palette.goToLineSection) {
                editor.goToLine(number)
            }]
        }

        let tabItems = documents.map { document in
            PaletteItem(id: "tab-\(document.id)", title: document.displayName, subtitle: document.locationDescription, section: Strings.Tabs.openTabs) { [weak self] in
                self?.select(document)
            }
        }
        if mode == .closedTabs {
            let items = closedTabs.reversed().map { closed in
                let age = closed.closedAt.formatted(.relative(presentation: .named))
                let place = closed.url.map { ($0.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath } ?? Strings.Tabs.unsaved
                return PaletteItem(id: "closed-\(closed.id)", title: closed.title, subtitle: Strings.Palette.closedSubtitle(place, age), section: Strings.Palette.recentlyClosedSection) { [weak self] in
                    self?.reopenClosedTab(closed.id)
                }
            }
            return FuzzyMatch.filter(items, query: trimmed)
        }

        if mode == .findInTabs { return searchTabs(query) }

        switch mode {
        case .closedTabs, .findInTabs: return []
        case .tabs, .line:
            return FuzzyMatch.filter(tabItems, query: trimmed)
        case .commands:
            return FuzzyMatch.filter(commandItems(), query: trimmed) + FuzzyMatch.filter(textToolItems(), query: trimmed)
                + FuzzyMatch.filter(tabItems, query: trimmed)
        }
    }

    private func commandItems() -> [PaletteItem] {
        var items: [PaletteItem] = []
        func add(_ title: String, _ shortcut: AppShortcut? = nil, enabled: Bool = true, _ action: @escaping () -> Void) {
            guard enabled else { return }
            items.append(PaletteItem(id: "cmd-\(title)", title: title, shortcut: shortcut?.display, section: Strings.Palette.commandsSection, action: action))
        }
        let document = selected
        let editor = selectedEditor
        let hasTab = document != nil

        add(Strings.Command.newTab, Shortcuts.newTab) { [weak self] in self?.newTab() }
        add(Strings.Command.open, Shortcuts.open) { [weak self] in self?.showOpenPanel() }
        add(Strings.Command.save, Shortcuts.save, enabled: hasTab) { [weak self] in if let document { self?.save(document) } }
        add(Strings.Command.saveAs, Shortcuts.saveAs, enabled: hasTab) { [weak self] in if let document { self?.saveAs(document) } }
        add(Strings.Command.saveAll, Shortcuts.saveAll) { [weak self] in self?.saveAll() }
        add(Strings.Command.closeTab, Shortcuts.closeTab, enabled: hasTab) { [weak self] in if let document { self?.close(document) } }
        if let document {
            add(document.isPinned ? Strings.Command.unpinTab : Strings.Command.pinTab) { [weak self] in self?.togglePin(document) }
        }
        add(Strings.Command.reopenClosedTab, Shortcuts.reopenClosedTab, enabled: canReopenClosedTab) { [weak self] in
            DispatchQueue.main.async { self?.showClosedTabs() }
        }
        add(Strings.Find.title, Shortcuts.find, enabled: hasTab) { [weak self] in self?.showFind(replace: false) }
        add(Strings.Find.findAndReplace, Shortcuts.findAndReplace, enabled: hasTab) { [weak self] in self?.showFind(replace: true) }
        add(Strings.Find.findInTabs, Shortcuts.findInTabs, enabled: hasTab) { [weak self] in
            DispatchQueue.main.async { self?.showFindInTabs() }
        }
        add(Strings.Command.goToLine, Shortcuts.goToLine, enabled: hasTab) { [weak self] in
            DispatchQueue.main.async { self?.showPalette(.line) }
        }
        if let editor {
            add(Strings.Command.duplicateLine, Shortcuts.duplicateLine) { editor.duplicateLines() }
            add(Strings.Command.deleteLine, Shortcuts.deleteLine) { editor.deleteLines() }
            add(Strings.Command.moveLineUp, Shortcuts.moveLineUp) { editor.moveLines(up: true) }
            add(Strings.Command.moveLineDown, Shortcuts.moveLineDown) { editor.moveLines(up: false) }
            add(Strings.Command.indent, Shortcuts.indent) { editor.shiftLines(right: true) }
            add(Strings.Command.outdent, Shortcuts.outdent) { editor.shiftLines(right: false) }
        }
        if let document, document.previewKind != nil {
            add(document.isPreviewing ? Strings.Command.showRawText : Strings.Command.showPreview, Shortcuts.togglePreview) { [weak self] in
                self?.togglePreview(document)
            }
        }
        add(isSplit ? Strings.Command.closeSplit : Strings.Command.splitEditor, Shortcuts.toggleSplit, enabled: hasTab) { [weak self] in
            self?.toggleSplit()
        }
        add(Strings.Command.focusOtherPane, Shortcuts.focusOtherPane, enabled: isSplit) { [weak self] in self?.focusOtherPane() }
        add(settings.wrapLines ? Strings.Command.turnWordWrapOff : Strings.Command.turnWordWrapOn, Shortcuts.wordWrap) { [weak self] in self?.settings.wrapLines.toggle() }
        add(settings.showLineNumbers ? Strings.Command.hideLineNumbers : Strings.Command.showLineNumbers) { [weak self] in self?.settings.showLineNumbers.toggle() }
        add(settings.tabsOnTop ? Strings.Command.showTabsInSidebar : Strings.Command.showTabsOnTop, Shortcuts.toggleTabsPosition) { [weak self] in self?.settings.tabsOnTop.toggle() }
        add(Strings.Command.zoomIn, Shortcuts.zoomIn) { [weak self] in self?.settings.zoom(by: 1) }
        add(Strings.Command.zoomOut, Shortcuts.zoomOut) { [weak self] in self?.settings.zoom(by: -1) }
        add(Strings.Command.actualSize, Shortcuts.actualSize) { [weak self] in self?.settings.resetZoom() }
        if let document {
            for ending in [LineEnding.lf, .crlf] where ending != document.lineEnding {
                add(Strings.Command.convertLineEndings(ending.label)) { [weak self] in self?.setLineEnding(ending, for: document) }
            }
            if document.fileURL != nil {
                add(Strings.Command.revealInFinder) { [weak self] in self?.revealInFinder(document) }
                add(Strings.Command.copyFilePath) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(document.fileURL?.path ?? "", forType: .string)
                }
            }
        }
        return items
    }

    private func textToolItems() -> [PaletteItem] {
        guard let document = selected, let editor = selectedEditor, !document.showsPreview else { return [] }
        // JSON tools only where they make sense; the rest work on any text.
        return TextTransform.allCases
            .filter { canRun($0, on: document) }
            .map { transform in
                PaletteItem(id: "tool-\(transform.rawValue)", title: transform.title, section: Strings.TextTools.section) { [weak self] in
                    self?.apply(transform, to: document, in: editor)
                }
            }
    }

    /// Opens find in all tabs, starting from the selected text when it's a short single line.
    public func showFindInTabs() {
        var query = ""
        if let editor = selectedEditor, (1...200).contains(editor.selection.length) {
            let selected = (editor.textView.string as NSString).substring(with: editor.selection)
            if !selected.contains("\n") { query = selected }
        }
        showPalette(.findInTabs, query: query)
    }

    #if DEBUG
    /// Runs one palette result as if it were picked, for checking actions from debug hooks.
    public func runPaletteItem(_ mode: PaletteRequest.Mode, query: String, at index: Int) {
        let items = paletteItems(mode: mode, query: query)
        guard items.indices.contains(index) else { return }
        items[index].action()
        dismissPalette()
    }
    #endif

    /// Matching lines in every open tab, grouped by tab: one result per line, case-insensitive.
    /// Capped, since the palette lists results rather than counting them.
    private func searchTabs(_ query: String) -> [PaletteItem] {
        if let cache = tabSearchCache, cache.query == query { return cache.items }
        var items: [PaletteItem] = []
        let limit = 300
        if !query.trimmingCharacters(in: .whitespaces).isEmpty {
            for document in documents where items.count < limit {
                let text = document.searchableText
                var lineIndex: LineIndex?
                var searchFrom = 0
                while items.count < limit, searchFrom < text.length {
                    let found = text.range(of: query, options: [.caseInsensitive], range: NSRange(location: searchFrom, length: text.length - searchFrom))
                    guard found.location != NSNotFound else { break }
                    let line = text.lineRange(for: NSRange(location: found.location, length: 0))
                    if lineIndex == nil { lineIndex = document.editor?.lineIndex ?? document.pendingLineIndex ?? LineIndex(string: text) }
                    let number = (lineIndex?.line(at: found.location) ?? 0) + 1
                    // One row per line; every match on it is marked, and counted when there are several.
                    let onLine = Self.matches(of: query, in: text, range: line)
                    let snippet = Self.snippet(of: text, line: line, match: found)
                    items.append(PaletteItem(
                        id: "match-\(document.id)-\(found.location)",
                        title: snippet,
                        titleHighlights: Self.matches(of: query, in: snippet as NSString, range: NSRange(location: 0, length: (snippet as NSString).length)),
                        subtitle: onLine.count > 1 ? Strings.Palette.lineMatches(number, onLine.count) : Strings.Palette.lineNumber(number),
                        section: document.displayName
                    ) { [weak self] in self?.select(range: found, in: document) })
                    searchFrom = line.upperBound
                }
            }
        }
        tabSearchCache = (query, items)
        return items
    }

    private static func matches(of query: String, in text: NSString, range: NSRange) -> [NSRange] {
        var found: [NSRange] = []
        var from = range.location
        while from < NSMaxRange(range) {
            let match = text.range(of: query, options: [.caseInsensitive], range: NSRange(location: from, length: NSMaxRange(range) - from))
            guard match.location != NSNotFound, match.length > 0 else { break }
            found.append(match)
            from = NSMaxRange(match)
        }
        return found
    }

    /// The line around a match, trimmed, and cut to keep the match in view.
    private static func snippet(of text: NSString, line: NSRange, match: NSRange) -> String {
        let lead = 40, total = 140
        var start = line.location
        var end = line.upperBound
        while end > start, let scalar = UnicodeScalar(text.character(at: end - 1)), CharacterSet.newlines.contains(scalar) { end -= 1 }
        var prefix = ""
        if match.location - start > lead {
            start = match.location - lead
            prefix = "…"
        }
        if end - start > total { end = start + total }
        let range = text.rangeOfComposedCharacterSequences(for: NSRange(location: start, length: max(0, end - start)))
        return prefix + text.substring(with: range).trimmingCharacters(in: .whitespaces)
    }

    /// Text tools need the text on screen: a tab in Raw view.
    public var canUseTextTools: Bool {
        guard let document = selected else { return false }
        return selectedEditor != nil && !document.showsPreview
    }

    /// JSON tools only for JSON tabs, which includes untitled and plain-text tabs whose text reads
    /// as JSON. The rest work on any text.
    public func canRun(_ transform: TextTransform, on document: Document) -> Bool {
        !transform.isJSONOnly || document.language == .json
    }

    /// Runs a text tool by its name (`formatJSON`, `sortLines` …) on the selected tab.
    public func runTextTool(named name: String) {
        guard let transform = TextTransform(rawValue: name), let document = selected, let editor = selectedEditor else { return }
        apply(transform, to: document, in: editor)
    }

    private func apply(_ transform: TextTransform, to document: Document, in editor: EditorController) {
        do throws(TextTransform.Failure) {
            try editor.apply(transform, indent: document.indentation.unit)
        } catch {
            presentMessage(error.message)
        }
    }
}
