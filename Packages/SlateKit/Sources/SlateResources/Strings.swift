import Foundation

/// Every user-facing string in the app. Values are looked up in `Localizable.xcstrings`, with the
/// English text as the default. Menu and palette items for the same action share one constant.
public enum Strings {
    public enum Command {
        public static var newTab: String { String(localized: "command.newTab", defaultValue: "New Tab", bundle: .module, comment: "File menu, palette and toolbar: open an empty tab") }
        public static var open: String { String(localized: "command.open", defaultValue: "Open…", bundle: .module, comment: "Open a file") }
        public static var openRecent: String { String(localized: "command.openRecent", defaultValue: "Open Recent", bundle: .module, comment: "Submenu of recently opened files") }
        public static var clearMenu: String { String(localized: "command.clearMenu", defaultValue: "Clear Menu", bundle: .module, comment: "Clears the recent files list") }
        public static var closeTab: String { String(localized: "command.closeTab", defaultValue: "Close Tab", bundle: .module, comment: "Close the selected tab") }
        public static var closeWindow: String { String(localized: "command.closeWindow", defaultValue: "Close Window", bundle: .module, comment: "Close the window") }
        public static var reopenClosedTab: String { String(localized: "command.reopenClosedTab", defaultValue: "Reopen Closed Tab…", bundle: .module, comment: "Bring back a recently closed tab") }
        public static var save: String { String(localized: "command.save", defaultValue: "Save", bundle: .module, comment: "Save the selected tab") }
        public static var saveAs: String { String(localized: "command.saveAs", defaultValue: "Save As…", bundle: .module, comment: "Save under a new name") }
        public static var saveAll: String { String(localized: "command.saveAll", defaultValue: "Save All", bundle: .module, comment: "Save every tab with changes") }
        public static var find: String { String(localized: "command.find", defaultValue: "Find…", bundle: .module, comment: "Edit menu item that opens the find bar") }
        public static var findAndReplace: String { String(localized: "command.findAndReplace", defaultValue: "Find and Replace…", bundle: .module, comment: "Edit menu item that opens find and replace") }
        public static var findNext: String { String(localized: "command.findNext", defaultValue: "Find Next", bundle: .module, comment: "Jump to the next match") }
        public static var findPrevious: String { String(localized: "command.findPrevious", defaultValue: "Find Previous", bundle: .module, comment: "Jump to the previous match") }
        public static var useSelectionForFind: String { String(localized: "command.useSelectionForFind", defaultValue: "Use Selection for Find", bundle: .module, comment: "Search for the selected text") }
        public static var replaceAndFindNext: String { String(localized: "command.replaceAndFindNext", defaultValue: "Replace and Find Next", bundle: .module, comment: "Replace the current match, then go to the next") }
        public static var replaceAll: String { String(localized: "command.replaceAll", defaultValue: "Replace All", bundle: .module, comment: "Replace every match") }
        public static var matchCase: String { String(localized: "command.matchCase", defaultValue: "Match Case", bundle: .module, comment: "Find option") }
        public static var regularExpression: String { String(localized: "command.regularExpression", defaultValue: "Regular Expression", bundle: .module, comment: "Find option") }
        public static var wholeWord: String { String(localized: "command.wholeWord", defaultValue: "Whole Word", bundle: .module, comment: "Find option") }
        public static var lineMenu: String { String(localized: "command.lineMenu", defaultValue: "Line", bundle: .module, comment: "Submenu of line editing commands") }
        public static var goToLine: String { String(localized: "command.goToLine", defaultValue: "Go to Line…", bundle: .module, comment: "Jump to a line number") }
        public static var duplicateLine: String { String(localized: "command.duplicateLine", defaultValue: "Duplicate Line", bundle: .module, comment: "Line command") }
        public static var deleteLine: String { String(localized: "command.deleteLine", defaultValue: "Delete Line", bundle: .module, comment: "Line command") }
        public static var moveLineUp: String { String(localized: "command.moveLineUp", defaultValue: "Move Line Up", bundle: .module, comment: "Line command") }
        public static var moveLineDown: String { String(localized: "command.moveLineDown", defaultValue: "Move Line Down", bundle: .module, comment: "Line command") }
        public static var indent: String { String(localized: "command.indent", defaultValue: "Indent", bundle: .module, comment: "Line command") }
        public static var outdent: String { String(localized: "command.outdent", defaultValue: "Outdent", bundle: .module, comment: "Line command") }
        public static var commandPalette: String { String(localized: "command.commandPalette", defaultValue: "Command Palette…", bundle: .module, comment: "View menu item that opens the command palette") }
        public static var commandPaletteTitle: String { String(localized: "command.commandPaletteTitle", defaultValue: "Command Palette", bundle: .module, comment: "Toolbar button for the command palette") }
        public static var goToTab: String { String(localized: "command.goToTab", defaultValue: "Go to Tab…", bundle: .module, comment: "Opens the tab switcher") }
        public static var tabsOnTop: String { String(localized: "command.tabsOnTop", defaultValue: "Tabs on Top", bundle: .module, comment: "View menu toggle") }
        public static var wordWrap: String { String(localized: "command.wordWrap", defaultValue: "Word Wrap", bundle: .module, comment: "View menu toggle") }
        public static var lineNumbers: String { String(localized: "command.lineNumbers", defaultValue: "Line Numbers", bundle: .module, comment: "View menu toggle") }
        public static var highlightCurrentLine: String { String(localized: "command.highlightCurrentLine", defaultValue: "Highlight Current Line", bundle: .module, comment: "View menu toggle") }
        public static var zoomIn: String { String(localized: "command.zoomIn", defaultValue: "Zoom In", bundle: .module, comment: "Make text larger") }
        public static var zoomOut: String { String(localized: "command.zoomOut", defaultValue: "Zoom Out", bundle: .module, comment: "Make text smaller") }
        public static var actualSize: String { String(localized: "command.actualSize", defaultValue: "Actual Size", bundle: .module, comment: "Reset text size") }
        public static var showNextTab: String { String(localized: "command.showNextTab", defaultValue: "Show Next Tab", bundle: .module, comment: "Window menu") }
        public static var showPreviousTab: String { String(localized: "command.showPreviousTab", defaultValue: "Show Previous Tab", bundle: .module, comment: "Window menu") }
        public static var lastTab: String { String(localized: "command.lastTab", defaultValue: "Last Tab", bundle: .module, comment: "Window menu item that selects the last tab") }
        public static func tab(_ number: Int) -> String {
            String(localized: "command.tab", defaultValue: "Tab \(number)", bundle: .module, comment: "Window menu item that selects tab number N")
        }
        public static var turnWordWrapOff: String { String(localized: "command.turnWordWrapOff", defaultValue: "Turn Word Wrap Off", bundle: .module, comment: "Command palette") }
        public static var turnWordWrapOn: String { String(localized: "command.turnWordWrapOn", defaultValue: "Turn Word Wrap On", bundle: .module, comment: "Command palette") }
        public static var hideLineNumbers: String { String(localized: "command.hideLineNumbers", defaultValue: "Hide Line Numbers", bundle: .module, comment: "Command palette") }
        public static var showLineNumbers: String { String(localized: "command.showLineNumbers", defaultValue: "Show Line Numbers", bundle: .module, comment: "Command palette") }
        public static var showTabsInSidebar: String { String(localized: "command.showTabsInSidebar", defaultValue: "Show Tabs in Sidebar", bundle: .module, comment: "Command palette") }
        public static var showTabsOnTop: String { String(localized: "command.showTabsOnTop", defaultValue: "Show Tabs on Top", bundle: .module, comment: "Command palette") }
        public static func convertLineEndings(_ ending: String) -> String {
            String(localized: "command.convertLineEndings", defaultValue: "Convert Line Endings to \(ending)", bundle: .module, comment: "Command palette; ending is LF or CRLF")
        }
        public static var checkForUpdates: String { String(localized: "command.checkForUpdates", defaultValue: "Check for Updates…", bundle: .module, comment: "App menu item") }
        public static var revealInFinder: String { String(localized: "command.revealInFinder", defaultValue: "Reveal in Finder", bundle: .module, comment: "Show the file in Finder") }
        public static var copyFilePath: String { String(localized: "command.copyFilePath", defaultValue: "Copy File Path", bundle: .module, comment: "Command palette") }
        public static var copyPath: String { String(localized: "command.copyPath", defaultValue: "Copy Path", bundle: .module, comment: "Tab context menu") }
        public static var closeOtherTabs: String { String(localized: "command.closeOtherTabs", defaultValue: "Close Other Tabs", bundle: .module, comment: "Tab context menu") }
        public static var saveEllipsis: String { String(localized: "command.saveEllipsis", defaultValue: "Save…", bundle: .module, comment: "Tab context menu for a tab that has no file yet") }
        public static func withShortcut(_ title: String, _ shortcut: String) -> String {
            String(localized: "command.withShortcut", defaultValue: "\(title) (\(shortcut))", bundle: .module, comment: "Tooltip: command name followed by its shortcut")
        }
    }

    public enum Tabs {
        public static var untitled: String { String(localized: "tabs.untitled", defaultValue: "Untitled", bundle: .module, comment: "Name of a tab with no text yet") }
        public static var openTabs: String { String(localized: "tabs.openTabs", defaultValue: "Open Tabs", bundle: .module, comment: "Sidebar header and palette section") }
        public static var unsaved: String { String(localized: "tabs.unsaved", defaultValue: "Unsaved", bundle: .module, comment: "Location of a tab that has no file") }
        public static var unsavedChanges: String { String(localized: "tabs.unsavedChanges", defaultValue: "Unsaved changes", bundle: .module, comment: "Tooltip on the dot next to a tab with unsaved edits") }
        public static func locationEdited(_ location: String) -> String {
            String(localized: "tabs.locationEdited", defaultValue: "\(location) · Edited", bundle: .module, comment: "Window subtitle for a file with unsaved edits")
        }
        public static var emptyTitle: String { String(localized: "tabs.emptyTitle", defaultValue: "No Open Tabs", bundle: .module, comment: "Empty state title") }
        public static var recentFiles: String { String(localized: "tabs.recentFiles", defaultValue: "Recent Files", bundle: .module, comment: "Start page section listing recently opened files") }
        public static var emptyMessage: String { String(localized: "tabs.emptyMessage", defaultValue: "Start a new tab or open a file.", bundle: .module, comment: "Empty state description") }
    }

    public enum Find {
        public static var title: String { String(localized: "find.title", defaultValue: "Find", bundle: .module, comment: "Find bar field placeholder, menu title and palette item") }
        public static var findAndReplace: String { String(localized: "find.findAndReplace", defaultValue: "Find and Replace", bundle: .module, comment: "Palette item") }
        public static var replace: String { String(localized: "find.replace", defaultValue: "Replace", bundle: .module, comment: "Button that replaces the current match") }
        public static var replacePlaceholder: String { String(localized: "find.replacePlaceholder", defaultValue: "Replace", bundle: .module, comment: "Replace field placeholder and button") }
        public static var all: String { String(localized: "find.all", defaultValue: "All", bundle: .module, comment: "Button that replaces every match") }
        public static var previousMatch: String { String(localized: "find.previousMatch", defaultValue: "Previous Match", bundle: .module, comment: "Find bar hover hint") }
        public static var nextMatch: String { String(localized: "find.nextMatch", defaultValue: "Next Match", bundle: .module, comment: "Find bar hover hint") }
        public static var hideReplace: String { String(localized: "find.hideReplace", defaultValue: "Hide Replace", bundle: .module, comment: "Find bar hover hint") }
        public static var showReplace: String { String(localized: "find.showReplace", defaultValue: "Show Replace", bundle: .module, comment: "Find bar hover hint") }
        public static var close: String { String(localized: "find.close", defaultValue: "Close", bundle: .module, comment: "Find bar hover hint") }
        public static var noResults: String { String(localized: "find.noResults", defaultValue: "No results", bundle: .module, comment: "Find status when nothing matches") }
        public static var invalidPattern: String { String(localized: "find.invalidPattern", defaultValue: "Invalid pattern", bundle: .module, comment: "Find status for a bad regular expression") }
        public static func matchPosition(_ current: Int, _ total: String) -> String {
            String(localized: "find.matchPosition", defaultValue: "\(current) of \(total)", bundle: .module, comment: "Find status, e.g. 3 of 12")
        }
    }

    public enum Palette {
        public static var commandsSection: String { String(localized: "palette.commandsSection", defaultValue: "Commands", bundle: .module, comment: "Section header in the command palette") }
        public static var recentlyClosedSection: String { String(localized: "palette.recentlyClosedSection", defaultValue: "Recently Closed", bundle: .module, comment: "Section header for closed tabs") }
        public static var goToLineSection: String { String(localized: "palette.goToLineSection", defaultValue: "Go to Line", bundle: .module, comment: "Section header for the line jump result") }
        public static func goToLineTitle(_ number: Int) -> String {
            String(localized: "palette.goToLineTitle", defaultValue: "Go to line \(number)", bundle: .module, comment: "Palette result for a line number")
        }
        public static func lineCount(_ count: String) -> String {
            String(localized: "palette.lineCount", defaultValue: "of \(count)", bundle: .module, comment: "Palette subtitle: total line count")
        }
        public static func closedSubtitle(_ place: String, _ age: String) -> String {
            String(localized: "palette.closedSubtitle", defaultValue: "\(place) · closed \(age)", bundle: .module, comment: "Closed tab subtitle: where it lived and when it closed")
        }
        public static var commandsPlaceholder: String { String(localized: "palette.commandsPlaceholder", defaultValue: "Search commands and tabs", bundle: .module, comment: "Command palette field placeholder") }
        public static var tabsPlaceholder: String { String(localized: "palette.tabsPlaceholder", defaultValue: "Go to tab, or :line", bundle: .module, comment: "Tab switcher field placeholder") }
        public static var closedTabsPlaceholder: String { String(localized: "palette.closedTabsPlaceholder", defaultValue: "Reopen a closed tab", bundle: .module, comment: "Closed tabs field placeholder") }
        public static func linePlaceholder(_ lineCount: String) -> String {
            String(localized: "palette.linePlaceholder", defaultValue: "Line number (1–\(lineCount))", bundle: .module, comment: "Go to line field placeholder")
        }
    }

    public enum StatusBar {
        public static var largeFileNote: String { String(localized: "statusBar.largeFileNote", defaultValue: "· Word wrap is off for large files", bundle: .module, comment: "Shown next to the cursor position in large files") }
        public static var indentationHeader: String { String(localized: "statusBar.indentationHeader", defaultValue: "Indentation", bundle: .module, comment: "Popover title") }
        public static var encodingHeader: String { String(localized: "statusBar.encodingHeader", defaultValue: "Save with Encoding", bundle: .module, comment: "Popover title") }
        public static var languageHeader: String { String(localized: "statusBar.languageHeader", defaultValue: "Syntax Coloring", bundle: .module, comment: "Popover title for the language picker") }
        public static var lineEndingsHeader: String { String(localized: "statusBar.lineEndingsHeader", defaultValue: "Line Endings", bundle: .module, comment: "Popover title") }
        public static func tabsWidth(_ width: Int) -> String {
            String(localized: "statusBar.tabsWidth", defaultValue: "Tabs: \(width)", bundle: .module, comment: "Indentation by tabs")
        }
        public static func spacesWidth(_ width: Int) -> String {
            String(localized: "statusBar.spacesWidth", defaultValue: "Spaces: \(width)", bundle: .module, comment: "Indentation by spaces")
        }
        public static func withBOM(_ encoding: String) -> String {
            String(localized: "statusBar.withBOM", defaultValue: "\(encoding) with BOM", bundle: .module, comment: "Encoding that writes a byte order mark")
        }
        public static var lineEndingLF: String { String(localized: "statusBar.lineEndingLF", defaultValue: "LF — macOS and Unix", bundle: .module, comment: "Line ending choice") }
        public static var lineEndingCRLF: String { String(localized: "statusBar.lineEndingCRLF", defaultValue: "CRLF — Windows", bundle: .module, comment: "Line ending choice") }
        public static var lineEndingCR: String { String(localized: "statusBar.lineEndingCR", defaultValue: "CR — Classic Mac", bundle: .module, comment: "Line ending choice") }
        public static var plainText: String { String(localized: "statusBar.plainText", defaultValue: "Plain Text", bundle: .module, comment: "File type of a tab with no known extension") }
    }

    public enum Editor {
        public static func cursor(line: Int, column: Int) -> String {
            String(localized: "editor.cursor", defaultValue: "Ln \(line), Col \(column)", bundle: .module, comment: "Status bar caret position")
        }
        public static func selected(_ characters: String) -> String {
            String(localized: "editor.selected", defaultValue: " (\(characters) selected)", bundle: .module, comment: "Status bar suffix: selected character count")
        }
        public static func selectedLines(_ characters: String, lines: Int) -> String {
            String(localized: "editor.selectedLines", defaultValue: " (\(characters) selected, \(lines) lines)", bundle: .module, comment: "Status bar suffix: selected characters across several lines")
        }
    }

    public enum Language {
        public static var shell: String { String(localized: "language.shell", defaultValue: "Shell", bundle: .module, comment: "Language name: shell scripts") }
        public static var log: String { String(localized: "language.log", defaultValue: "Log", bundle: .module, comment: "Language name: log files") }
    }

    public enum Settings {
        public static var appearance: String { String(localized: "settings.appearance", defaultValue: "Appearance", bundle: .module, comment: "Settings picker: light or dark mode") }
        public static var appearanceSystem: String { String(localized: "settings.appearanceSystem", defaultValue: "System", bundle: .module, comment: "Appearance choice: follow macOS") }
        public static var appearanceLight: String { String(localized: "settings.appearanceLight", defaultValue: "Light", bundle: .module, comment: "Appearance choice") }
        public static var appearanceDark: String { String(localized: "settings.appearanceDark", defaultValue: "Dark", bundle: .module, comment: "Appearance choice") }
        public static var editorSection: String { String(localized: "settings.editorSection", defaultValue: "Editor", bundle: .module, comment: "Settings section") }
        public static var fontSize: String { String(localized: "settings.fontSize", defaultValue: "Font size", bundle: .module, comment: "Settings picker") }
        public static func points(_ size: Int) -> String {
            String(localized: "settings.points", defaultValue: "\(size) pt", bundle: .module, comment: "Font size choice")
        }
        public static var wrapLongLines: String { String(localized: "settings.wrapLongLines", defaultValue: "Wrap long lines", bundle: .module, comment: "Settings toggle") }
        public static var showLineNumbers: String { String(localized: "settings.showLineNumbers", defaultValue: "Show line numbers", bundle: .module, comment: "Settings toggle") }
        public static var highlightCurrentLine: String { String(localized: "settings.highlightCurrentLine", defaultValue: "Highlight current line", bundle: .module, comment: "Settings toggle") }
        public static var indentationForNewTabs: String { String(localized: "settings.indentationForNewTabs", defaultValue: "Indentation for new tabs", bundle: .module, comment: "Settings picker") }
        public static var windowSection: String { String(localized: "settings.windowSection", defaultValue: "Window", bundle: .module, comment: "Settings section") }
        public static var tabs: String { String(localized: "settings.tabs", defaultValue: "Tabs", bundle: .module, comment: "Settings picker") }
        public static var tabsInSidebar: String { String(localized: "settings.tabsInSidebar", defaultValue: "In the sidebar", bundle: .module, comment: "Settings choice") }
        public static var tabsAlongTop: String { String(localized: "settings.tabsAlongTop", defaultValue: "Along the top", bundle: .module, comment: "Settings choice") }
        public static var updatesSection: String { String(localized: "settings.updatesSection", defaultValue: "Updates", bundle: .module, comment: "Settings section") }
        public static var checkAutomatically: String { String(localized: "settings.checkAutomatically", defaultValue: "Check for updates automatically", bundle: .module, comment: "Settings toggle") }
        public static func autosaveNote(_ appName: String) -> String {
            String(localized: "settings.autosaveNote", defaultValue: "Unsaved tabs are saved automatically and come back when you reopen \(appName).", bundle: .module, comment: "Settings footnote")
        }
    }

    public enum Alert {
        public static func saveChangesTitle(_ name: String) -> String {
            String(localized: "alert.saveChangesTitle", defaultValue: "Save changes to “\(name)”?", bundle: .module, comment: "Alert title when closing a tab with unsaved changes")
        }
        public static func saveChangesDetail(_ appName: String) -> String {
            String(localized: "alert.saveChangesDetail", defaultValue: "If you don't save, you can reopen this tab until you quit \(appName).", bundle: .module, comment: "Alert detail when closing a tab with unsaved changes")
        }
        public static var save: String { Command.save }
        public static var dontSave: String { String(localized: "alert.dontSave", defaultValue: "Don't Save", bundle: .module, comment: "Alert button") }
        public static var cancel: String { String(localized: "alert.cancel", defaultValue: "Cancel", bundle: .module, comment: "Alert button") }
        public static func encodingCannotRepresent(_ name: String, _ encoding: String) -> String {
            String(localized: "alert.encodingCannotRepresent", defaultValue: "Some characters in “\(name)” can't be saved as \(encoding).", bundle: .module, comment: "Alert title when an encoding would lose characters")
        }
        public static var encodingUnchanged: String { String(localized: "alert.encodingUnchanged", defaultValue: "The encoding was not changed.", bundle: .module, comment: "Alert detail") }
        public static func fileNotFound(_ name: String) -> String {
            String(localized: "alert.fileNotFound", defaultValue: "“\(name)” can't be found.", bundle: .module, comment: "Alert title for a missing recent file")
        }
        public static var fileNotFoundDetail: String { String(localized: "alert.fileNotFoundDetail", defaultValue: "It may have been moved or deleted.", bundle: .module, comment: "Alert detail") }
        public static func cannotOpen(_ appName: String, _ name: String) -> String {
            String(localized: "alert.cannotOpen", defaultValue: "\(appName) can't open “\(name)”.", bundle: .module, comment: "Alert title when a file fails to load")
        }
        public static func cannotSave(_ name: String) -> String {
            String(localized: "alert.cannotSave", defaultValue: "“\(name)” couldn't be saved.", bundle: .module, comment: "Alert title when saving fails")
        }
    }

    public enum Banner {
        public static func changedByAnotherApp(_ name: String) -> String {
            String(localized: "banner.changedByAnotherApp", defaultValue: "“\(name)” was changed by another app.", bundle: .module, comment: "Banner shown when a file with unsaved edits changes on disk")
        }
        public static var keepMyVersion: String { String(localized: "banner.keepMyVersion", defaultValue: "Keep My Version", bundle: .module, comment: "Banner button") }
        public static var reload: String { String(localized: "banner.reload", defaultValue: "Reload", bundle: .module, comment: "Banner button") }
    }

    public enum Error {
        public static func binaryFile(_ appName: String) -> String {
            String(localized: "error.binaryFile", defaultValue: "This looks like a binary file, so \(appName) can't open it as text.", bundle: .module, comment: "Shown when a file is not text")
        }
        public static func cannotEncode(_ encoding: String) -> String {
            String(localized: "error.cannotEncode", defaultValue: "Some characters can't be saved as \(encoding). Change the encoding to UTF-8 and save again.", bundle: .module, comment: "Shown when the file's encoding can't hold the text")
        }
    }
}
