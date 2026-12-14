import AppKit
import FindFeature
import SlateResources
import SwiftUI
import WorkspaceFeature

struct SlateCommands: Commands {
    let workspace: Workspace

    private var hasTab: Bool { workspace.selected != nil }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button(Strings.Command.newTab) { workspace.newTab() }
                .keyboardShortcut(Shortcuts.newTab)
            Button(Strings.Command.open) { workspace.showOpenPanel() }
                .keyboardShortcut(Shortcuts.open)
            Menu(Strings.Command.openRecent) {
                ForEach(workspace.recentFiles, id: \.path) { recent in
                    Button((recent.path as NSString).lastPathComponent) { workspace.openRecent(recent) }
                }
                if !workspace.recentFiles.isEmpty { Divider() }
                Button(Strings.Command.clearMenu) { workspace.clearRecentFiles() }
                    .disabled(workspace.recentFiles.isEmpty)
            }
        }

        CommandGroup(replacing: .saveItem) {
            Button(Strings.Command.closeTab) {
                if let document = workspace.selected { workspace.close(document) } else { NSApp.keyWindow?.performClose(nil) }
            }
            .keyboardShortcut(Shortcuts.closeTab)
            Button(Strings.Command.closeWindow) { NSApp.keyWindow?.performClose(nil) }
                .keyboardShortcut(Shortcuts.closeWindow)
            Button(Strings.Command.reopenClosedTab) { workspace.showClosedTabs() }
                .keyboardShortcut(Shortcuts.reopenClosedTab)
                .disabled(!workspace.canReopenClosedTab)
            Divider()
            Button(Strings.Command.save) { if let document = workspace.selected { workspace.save(document) } }
                .keyboardShortcut(Shortcuts.save)
                .disabled(!hasTab)
            Button(Strings.Command.saveAs) { if let document = workspace.selected { workspace.saveAs(document) } }
                .keyboardShortcut(Shortcuts.saveAs)
                .disabled(!hasTab)
            Button(Strings.Command.saveAll) { workspace.saveAll() }
                .keyboardShortcut(Shortcuts.saveAll)
        }

        // ⌘P belongs to the tab switcher; a plain-text editor has little use for printing.
        CommandGroup(replacing: .printItem) {}

        CommandGroup(replacing: .textEditing) {
            Menu("Find") {
                Button(Strings.Command.find) { workspace.showFind(replace: false) }
                    .keyboardShortcut(Shortcuts.find)
                Button(Strings.Command.findAndReplace) { workspace.showFind(replace: true) }
                    .keyboardShortcut(Shortcuts.findAndReplace)
                Button(Strings.Command.findInTabs) { workspace.showFindInTabs() }
                    .keyboardShortcut(Shortcuts.findInTabs)
                    .disabled(workspace.documents.isEmpty)
                Button(Strings.Command.findNext) { workspace.find.next() }
                    .keyboardShortcut(Shortcuts.findNext)
                Button(Strings.Command.findPrevious) { workspace.find.previous() }
                    .keyboardShortcut(Shortcuts.findPrevious)
                Button(Strings.Command.useSelectionForFind) { workspace.find.useSelectionForFind() }
                    .keyboardShortcut(Shortcuts.useSelectionForFind)
                Divider()
                Button(Strings.Command.replaceAndFindNext) { workspace.find.replaceCurrent() }
                    .keyboardShortcut(Shortcuts.replaceAndFindNext)
                Button(Strings.Command.replaceAll) { workspace.find.replaceAll() }
                    .keyboardShortcut(Shortcuts.replaceAll)
                Divider()
                Toggle(Strings.Command.matchCase, isOn: findBinding(\.matchCase))
                    .keyboardShortcut(Shortcuts.matchCase)
                Toggle(Strings.Command.regularExpression, isOn: findBinding(\.isRegex))
                    .keyboardShortcut(Shortcuts.regularExpression)
                Toggle(Strings.Command.wholeWord, isOn: findBinding(\.wholeWord))
                    .keyboardShortcut(Shortcuts.wholeWord)
            }
            .disabled(!hasTab)
            Menu("Line") {
                Button(Strings.Command.goToLine) { workspace.showPalette(.line) }
                    .keyboardShortcut(Shortcuts.goToLine)
                Divider()
                Button(Strings.Command.duplicateLine) { workspace.selectedEditor?.duplicateLines() }
                    .keyboardShortcut(Shortcuts.duplicateLine)
                Button(Strings.Command.deleteLine) { workspace.selectedEditor?.deleteLines() }
                    .keyboardShortcut(Shortcuts.deleteLine)
                Button(Strings.Command.moveLineUp) { workspace.selectedEditor?.moveLines(up: true) }
                    .keyboardShortcut(Shortcuts.moveLineUp)
                Button(Strings.Command.moveLineDown) { workspace.selectedEditor?.moveLines(up: false) }
                    .keyboardShortcut(Shortcuts.moveLineDown)
                Divider()
                Button(Strings.Command.indent) { workspace.selectedEditor?.shiftLines(right: true) }
                    .keyboardShortcut(Shortcuts.indent)
                Button(Strings.Command.outdent) { workspace.selectedEditor?.shiftLines(right: false) }
                    .keyboardShortcut(Shortcuts.outdent)
            }
            .disabled(!hasTab)
        }

        // Slate has no Apple Help Book, so the default item only says help isn't available.
        CommandGroup(replacing: .help) {
            Button(Strings.Help.appHelp(AppInfo.name)) { NSWorkspace.shared.open(AppInfo.helpURL) }
                .keyboardShortcut("?", modifiers: .command)
            Button(Strings.Help.whatsNew) { NSWorkspace.shared.open(AppInfo.releasesURL) }
            Divider()
            Button(Strings.Help.reportIssue) { NSWorkspace.shared.open(AppInfo.newIssueURL) }
        }

        CommandMenu(Strings.TextTools.menu) {
            TextToolsMenu(workspace: workspace)
        }

        CommandGroup(after: .sidebar) {
            Button(Strings.Command.commandPalette) { workspace.showPalette(.commands) }
                .keyboardShortcut(Shortcuts.commandPalette)
            Button(Strings.Command.goToTab) { workspace.showPalette(.tabs) }
                .keyboardShortcut(Shortcuts.goToTab)
            Divider()
            Button(workspace.selected?.isPreviewing == true ? Strings.Command.showRawText : Strings.Command.showPreview) {
                if let document = workspace.selected { workspace.togglePreview(document) }
            }
            .keyboardShortcut(Shortcuts.togglePreview)
            .disabled(workspace.selected?.previewKind == nil)
            Button(workspace.isSplit ? Strings.Command.closeSplit : Strings.Command.splitEditor) { workspace.toggleSplit() }
                .keyboardShortcut(Shortcuts.toggleSplit)
                .disabled(workspace.selected == nil)
            Button(Strings.Command.focusOtherPane) { workspace.focusOtherPane() }
                .keyboardShortcut(Shortcuts.focusOtherPane)
                .disabled(!workspace.isSplit)
            Divider()
            Toggle(Strings.Command.tabsOnTop, isOn: binding(\.tabsOnTop))
            Toggle(Strings.Command.wordWrap, isOn: binding(\.wrapLines))
                .keyboardShortcut(Shortcuts.wordWrap)
            Toggle(Strings.Command.lineNumbers, isOn: binding(\.showLineNumbers))
            Toggle(Strings.Command.highlightCurrentLine, isOn: binding(\.highlightCurrentLine))
            Divider()
            Button(Strings.Command.zoomIn) { workspace.settings.zoom(by: 1) }
                .keyboardShortcut(Shortcuts.zoomIn)
            Button(Strings.Command.zoomOut) { workspace.settings.zoom(by: -1) }
                .keyboardShortcut(Shortcuts.zoomOut)
            Button(Strings.Command.actualSize) { workspace.settings.resetZoom() }
                .keyboardShortcut(Shortcuts.actualSize)
            Divider()
        }

        CommandGroup(before: .windowList) {
            Button(Strings.Command.showNextTab) { workspace.selectAdjacentTab(offset: 1) }
                .keyboardShortcut(Shortcuts.showNextTab)
            Button(Strings.Command.showPreviousTab) { workspace.selectAdjacentTab(offset: -1) }
                .keyboardShortcut(Shortcuts.showPreviousTab)
            ForEach(1...9, id: \.self) { number in
                Button(number == 9 ? Strings.Command.lastTab : Strings.Command.tab(number)) { workspace.selectTab(number: number) }
                    .keyboardShortcut(KeyEquivalent(Character(String(number))))
            }
            Divider()
        }
    }

    private func findBinding(_ keyPath: ReferenceWritableKeyPath<FindModel, Bool>) -> Binding<Bool> {
        Binding(get: { workspace.find[keyPath: keyPath] }, set: { workspace.find[keyPath: keyPath] = $0 })
    }

        private func binding(_ keyPath: ReferenceWritableKeyPath<AppSettings, Bool>) -> Binding<Bool> {
        Binding(get: { workspace.settings[keyPath: keyPath] }, set: { workspace.settings[keyPath: keyPath] = $0 })
    }
}
