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

        switch mode {
        case .closedTabs: return []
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
        add(Strings.Command.reopenClosedTab, Shortcuts.reopenClosedTab, enabled: canReopenClosedTab) { [weak self] in
            DispatchQueue.main.async { self?.showClosedTabs() }
        }
        add(Strings.Find.title, Shortcuts.find, enabled: hasTab) { [weak self] in self?.showFind(replace: false) }
        add(Strings.Find.findAndReplace, Shortcuts.findAndReplace, enabled: hasTab) { [weak self] in self?.showFind(replace: true) }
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
        let isJSON = document.language == .json || document.language == nil
        return TextTransform.allCases
            .filter { isJSON || ($0 != .formatJSON && $0 != .minifyJSON) }
            .map { transform in
                PaletteItem(id: "tool-\(transform.rawValue)", title: transform.title, section: Strings.TextTools.section) { [weak self] in
                    self?.apply(transform, to: document, in: editor)
                }
            }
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
