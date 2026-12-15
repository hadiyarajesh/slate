import AppKit
import Observation
import SlateResources

/// Visual settings shared by every editor in the window.
public struct EditorSettings: Equatable, Sendable {
    public var fontSize: CGFloat
    public var wrapLines: Bool
    public var showLineNumbers: Bool
    public var highlightCurrentLine: Bool
    /// Only compared, to redraw when it changes; the colors themselves come from `Theme`.
    public var themes: ThemeChoice

    public init(fontSize: CGFloat = 13, wrapLines: Bool = true, showLineNumbers: Bool = true, highlightCurrentLine: Bool = true,
                themes: ThemeChoice = ThemeChoice()) {
        self.fontSize = fontSize
        self.wrapLines = wrapLines
        self.showLineNumbers = showLineNumbers
        self.highlightCurrentLine = highlightCurrentLine
        self.themes = themes
    }

    public static let minFontSize: CGFloat = 9
    public static let maxFontSize: CGFloat = 36

    var font: NSFont { .monospacedSystemFont(ofSize: fontSize, weight: .regular) }
}

/// Caret position for the status bar. Observed by SwiftUI, updated on every selection change.
@Observable
public final class CursorInfo {
    public var line = 1
    public var column = 1
    public var selectedCharacters = 0
    public var selectedLines = 0

    public init() {}

    public var summary: String {
        var text = Strings.Editor.cursor(line: line, column: column)
        if selectedCharacters > 0 {
            text += selectedLines > 1
                ? Strings.Editor.selectedLines(selectedCharacters.formatted(), lines: selectedLines)
                : Strings.Editor.selected(selectedCharacters.formatted())
        }
        return text
    }
}
