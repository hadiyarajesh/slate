import SwiftUI

/// A keyboard shortcut plus the text shown for it in the palette and hover hints.
public struct AppShortcut: Sendable {
    public let key: KeyEquivalent
    public let modifiers: EventModifiers
    public let display: String

    public init(_ key: KeyEquivalent, _ modifiers: EventModifiers = .command, display: String) {
        self.key = key
        self.modifiers = modifiers
        self.display = display
    }
}

public extension View {
    func keyboardShortcut(_ shortcut: AppShortcut) -> some View {
        keyboardShortcut(shortcut.key, modifiers: shortcut.modifiers)
    }
}

/// Every shortcut in the app. Constants marked display-only are not bound to a menu item.
public enum Shortcuts {
    public static let newTab = AppShortcut("n", display: "⌘N")
    public static let open = AppShortcut("o", display: "⌘O")
    public static let closeTab = AppShortcut("w", display: "⌘W")
    public static let closeWindow = AppShortcut("w", [.command, .shift], display: "⇧⌘W")
    public static let reopenClosedTab = AppShortcut("t", [.command, .shift], display: "⇧⌘T")
    public static let save = AppShortcut("s", display: "⌘S")
    public static let saveAs = AppShortcut("s", [.command, .shift], display: "⇧⌘S")
    public static let saveAll = AppShortcut("s", [.command, .option], display: "⌥⌘S")

    public static let find = AppShortcut("f", display: "⌘F")
    public static let findAndReplace = AppShortcut("f", [.command, .option], display: "⌥⌘F")
    public static let findInTabs = AppShortcut("f", [.command, .shift], display: "⇧⌘F")
    public static let findNext = AppShortcut("g", display: "⌘G")
    public static let findPrevious = AppShortcut("g", [.command, .shift], display: "⇧⌘G")
    public static let useSelectionForFind = AppShortcut("e", display: "⌘E")
    public static let replaceAndFindNext = AppShortcut("e", [.command, .option], display: "⌥⌘E")
    public static let replaceAll = AppShortcut(.return, [.control, .option], display: "⌃⌥↩")
    public static let matchCase = AppShortcut("c", [.command, .option], display: "⌥⌘C")
    public static let regularExpression = AppShortcut("r", [.command, .option], display: "⌥⌘R")
    public static let wholeWord = AppShortcut("w", [.command, .option], display: "⌥⌘W")

    public static let goToLine = AppShortcut("l", display: "⌘L")
    public static let duplicateLine = AppShortcut("d", [.command, .shift], display: "⇧⌘D")
    public static let deleteLine = AppShortcut("k", [.control, .shift], display: "⌃⇧K")
    public static let moveLineUp = AppShortcut(.upArrow, [.control, .command], display: "⌃⌘↑")
    public static let moveLineDown = AppShortcut(.downArrow, [.control, .command], display: "⌃⌘↓")
    public static let indent = AppShortcut("]", display: "⌘]")
    public static let outdent = AppShortcut("[", display: "⌘[")

    public static let commandPalette = AppShortcut("p", [.command, .shift], display: "⇧⌘P")
    public static let goToTab = AppShortcut("p", display: "⌘P")
    public static let togglePreview = AppShortcut("p", [.command, .option], display: "⌥⌘P")
    public static let toggleSplit = AppShortcut("\\", display: "⌘\\")
    public static let focusOtherPane = AppShortcut("\\", [.command, .option], display: "⌥⌘\\")
    public static let wordWrap = AppShortcut("l", [.command, .option], display: "⌥⌘L")
    public static let zoomIn = AppShortcut("=", display: "⌘+")
    public static let zoomOut = AppShortcut("-", display: "⌘−")
    public static let actualSize = AppShortcut("0", display: "⌘0")
    public static let showNextTab = AppShortcut("]", [.command, .shift], display: "⇧⌘]")
    /// Bound by a key monitor in the app delegate: menus can't take Control-Tab from a text view.
    public static let cycleNextTab = AppShortcut(.tab, [.control], display: "⌃⇥")
    public static let cyclePreviousTab = AppShortcut(.tab, [.control, .shift], display: "⌃⇧⇥")
    public static let showPreviousTab = AppShortcut("[", [.command, .shift], display: "⇧⌘[")

    /// Display-only: listed in the command palette, no menu binding.
    public static let toggleTabsPosition = AppShortcut("s", [.control, .command], display: "⌃⌘S")
    /// Display-only: Esc closes the find bar and the palette.
    public static let escape = AppShortcut(.escape, [], display: "Esc")
}
