import AppKit
import EditorKit
import Foundation
import Observation
import SlateCore
import SlateResources

public enum AppearanceMode: String, CaseIterable, Sendable {
    case system, light, dark

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// User preferences, stored in UserDefaults.
@Observable
public final class AppSettings {
    /// Applied app-wide, so every window, Settings included, switches at once.
    public var appearance: AppearanceMode { didSet { persist(); applyAppearance() } }
    public var lightTheme: LightTheme { didSet { Theme.choice = themes; persist() } }
    public var darkTheme: DarkTheme { didSet { Theme.choice = themes; persist() } }
    public var fontSize: Double { didSet { persist() } }
    public var wrapLines: Bool { didSet { persist() } }
    public var showLineNumbers: Bool { didSet { persist() } }
    public var highlightCurrentLine: Bool { didSet { persist() } }
    /// Tabs along the top with the sidebar hidden, instead of tabs in the sidebar.
    public var tabsOnTop: Bool { didSet { persist() } }
    public var defaultIndentation: Indentation { didSet { persist() } }

    @ObservationIgnored var onEditorSettingsChange: (() -> Void)?
    @ObservationIgnored private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.fontSize: 13.0, Key.wrapLines: true, Key.showLineNumbers: true,
            Key.highlightCurrentLine: true, Key.tabsOnTop: false,
            Key.indentUsesTabs: false, Key.indentWidth: 4, Key.appearance: AppearanceMode.system.rawValue,
            Key.lightTheme: LightTheme.slate.rawValue, Key.darkTheme: DarkTheme.slate.rawValue,
        ])
        appearance = AppearanceMode(rawValue: defaults.string(forKey: Key.appearance) ?? "") ?? .system
        lightTheme = LightTheme(rawValue: defaults.string(forKey: Key.lightTheme) ?? "") ?? .slate
        darkTheme = DarkTheme(rawValue: defaults.string(forKey: Key.darkTheme) ?? "") ?? .slate
        fontSize = defaults.double(forKey: Key.fontSize)
        wrapLines = defaults.bool(forKey: Key.wrapLines)
        showLineNumbers = defaults.bool(forKey: Key.showLineNumbers)
        highlightCurrentLine = defaults.bool(forKey: Key.highlightCurrentLine)
        tabsOnTop = defaults.bool(forKey: Key.tabsOnTop)
        defaultIndentation = Indentation(usesTabs: defaults.bool(forKey: Key.indentUsesTabs), width: defaults.integer(forKey: Key.indentWidth))
        Theme.choice = themes
    }

    public var themes: ThemeChoice { ThemeChoice(light: lightTheme, dark: darkTheme) }

    /// Call once the app has launched; NSApp doesn't exist yet when settings are first loaded.
    public func applyAppearance() {
        NSApp?.appearance = appearance.nsAppearance
    }

    public var editor: EditorSettings {
        EditorSettings(fontSize: CGFloat(fontSize), wrapLines: wrapLines, showLineNumbers: showLineNumbers, highlightCurrentLine: highlightCurrentLine, themes: themes)
    }

    public func zoom(by delta: Double) {
        fontSize = min(max(fontSize + delta, Double(EditorSettings.minFontSize)), Double(EditorSettings.maxFontSize))
    }

    public func resetZoom() { fontSize = 13 }

    private func persist() {
        defaults.set(appearance.rawValue, forKey: Key.appearance)
        defaults.set(lightTheme.rawValue, forKey: Key.lightTheme)
        defaults.set(darkTheme.rawValue, forKey: Key.darkTheme)
        defaults.set(fontSize, forKey: Key.fontSize)
        defaults.set(wrapLines, forKey: Key.wrapLines)
        defaults.set(showLineNumbers, forKey: Key.showLineNumbers)
        defaults.set(highlightCurrentLine, forKey: Key.highlightCurrentLine)
        defaults.set(tabsOnTop, forKey: Key.tabsOnTop)
        defaults.set(defaultIndentation.usesTabs, forKey: Key.indentUsesTabs)
        defaults.set(defaultIndentation.width, forKey: Key.indentWidth)
        onEditorSettingsChange?()
    }

    private enum Key {
        static let appearance = "window.appearance"
        static let lightTheme = "window.lightTheme"
        static let darkTheme = "window.darkTheme"
        static let fontSize = "editor.fontSize"
        static let wrapLines = "editor.wrapLines"
        static let showLineNumbers = "editor.showLineNumbers"
        static let highlightCurrentLine = "editor.highlightCurrentLine"
        static let tabsOnTop = "window.tabsOnTop"
        static let indentUsesTabs = "editor.indentUsesTabs"
        static let indentWidth = "editor.indentWidth"
    }
}
