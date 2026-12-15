import AppKit
import SwiftUI

/// UI colors used across the editor and its chrome. AppKit surfaces use the `NSColor` values and
/// SwiftUI views use the `Color` ones. The `NSColor` values are computed so they follow appearance changes.
public enum Theme {
    // MARK: Themes

    /// The light and dark themes in use. Set by the app's settings; the colors below follow it.
    nonisolated(unsafe) public static var choice = ThemeChoice()

    // MARK: Editor (AppKit)

    public static let editorBackground = themed(\.editorBackground, otherwise: .textBackgroundColor)
    public static let editorText = themed(\.text, otherwise: .textColor)
    public static var caret: NSColor { .controlAccentColor }
    public static var currentLineHighlight: NSColor { NSColor.controlAccentColor.withAlphaComponent(0.07) }
    public static var bracketMatchFill: NSColor { NSColor.controlAccentColor.withAlphaComponent(0.12) }
    public static var bracketMatchStroke: NSColor { NSColor.controlAccentColor.withAlphaComponent(0.55) }
    public static var findMatchFill: NSColor { NSColor.systemYellow.withAlphaComponent(0.2) }
    public static var findCurrentMatchFill: NSColor { NSColor.systemOrange.withAlphaComponent(0.42) }
    public static var findCurrentMatchStroke: NSColor { .systemOrange }
    public static let lineNumberText = themed(\.lineNumber, otherwise: .tertiaryLabelColor)
    public static let lineNumberCurrentText = themed(\.lineNumberCurrent, otherwise: .secondaryLabelColor)

    /// A color from the current theme, or `system` where the theme keeps the macOS color.
    private static func themed(_ role: KeyPath<Palette, UInt32?> & Sendable, otherwise system: NSColor, choice: (@Sendable () -> ThemeChoice)? = nil) -> NSColor {
        NSColor(name: nil) { appearance in
            let current = choice?() ?? Theme.choice
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            if let hex = current.palette(dark: isDark)[keyPath: role] { return NSColor(hex: hex) }
            var resolved = system
            appearance.performAsCurrentDrawingAppearance { resolved = system.usingColorSpace(.sRGB) ?? system }
            return resolved
        }
    }

    // MARK: Syntax colors (AppKit), tuned separately for light and dark

    /// Syntax colors, shared by the editor and the Markdown preview's code blocks.
    public enum Syntax: String, CaseIterable, Sendable {
        case keyword, type, string, number, comment, key, tag, attribute, error, warning

        private var hex: (light: UInt32, dark: UInt32) {
            switch self {
            case .keyword: (0xAD3DA4, 0xFF7AB2)
            case .type: (0x6C36A9, 0xD0A8FF)
            case .string: (0xC41A16, 0xFF8170)
            case .number: (0x1C00CF, 0xD9C97C)
            case .comment: (0x707F8C, 0x7F8C98)
            case .key: (0x0B6E80, 0x6BD3C9)
            case .tag: (0x0F68A0, 0x5DD8FF)
            case .attribute: (0x8A5A00, 0xFFA14F)
            case .error: (0xD12F1B, 0xFF6B5E)
            case .warning: (0xB25E00, 0xFFB340)
            }
        }

        /// The theme's own color for this style, if it has one, else the shared one.
        func hex(dark: Bool, in choice: ThemeChoice) -> UInt32 {
            if self == .comment, let comment = choice.palette(dark: dark).comment { return comment }
            return dark ? hex.dark : hex.light
        }

        /// One shared instance per style, so equal colors compare equal and attribute runs merge.
        public var color: NSColor { Self.colors[self]! }

        private static let colors: [Syntax: NSColor] = Dictionary(uniqueKeysWithValues: allCases.map { style in
            let hex = style.hex
            return (style, NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                return NSColor(hex: style.hex(dark: isDark, in: Theme.choice))
            })
        })

        /// CSS custom properties (`--syntax-keyword` …) for light and dark appearance.
        public static var cssVariables: String {
            func block(_ dark: Bool) -> String {
                allCases.map { "--syntax-\($0.rawValue): #\(String(format: "%06X", $0.hex(dark: dark, in: Theme.choice)));" }.joined(separator: " ")
            }
            return ":root { \(block(false)) }\n@media (prefers-color-scheme: dark) { :root { \(block(true)) } }"
        }
    }

    // MARK: Window chrome (SwiftUI)

    /// The editor's background in SwiftUI. Takes the theme choice so views redraw when it changes.
    public static func editorBackgroundColor(_ choice: ThemeChoice) -> Color {
        Color(nsColor: themed(\.editorBackground, otherwise: .textBackgroundColor, choice: { choice }))
    }

    /// The sidebar's fill; clear where the theme keeps the system sidebar.
    public static func sidebarBackgroundColor(_ choice: ThemeChoice) -> Color {
        Color(nsColor: themed(\.sidebar, otherwise: .clear, choice: { choice }))
    }
    public static let tabBarBackground = Color.black.opacity(0.12)
    /// A find-in-tabs match inside a palette row, on a plain and on a selected row.
    public static let paletteMatchFill = Color.yellow.opacity(0.35)
    public static let paletteMatchSelectedFill = Color.white.opacity(0.3)
    public static let paneHeaderFill = Color.primary.opacity(0.03)
    /// The invalid-JSON excerpt: its card, the line with the problem, and the problem itself.
    public static let excerptFill = Color.primary.opacity(0.04)
    public static let errorLineFill = Color.red.opacity(0.12)
    public static let errorMarkFill = Color.red.opacity(0.75)
    public static let errorMarkText = Color.white
    public static let paneHeaderFocusedFill = Color.primary.opacity(0.06)
    public static let tabDivider = Color.primary.opacity(0.14)
    public static let tabHoverFill = Color.primary.opacity(0.07)
    public static let tabCloseHoverFill = Color.primary.opacity(0.08)
    public static let sidebarSelectedFill = Color.primary.opacity(0.11)
    public static let sidebarHoverFill = Color.primary.opacity(0.05)
    public static let unsavedDot = Color.accentColor
    public static let startCardFill = Color.primary.opacity(0.04)
    public static let startCardStroke = Color.primary.opacity(0.08)
    public static let startRowHoverFill = Color.primary.opacity(0.07)
    public static let statusPickerHoverFill = Color.secondary.opacity(0.14)

    public static func sidebarBadgeText(isSavedFile: Bool) -> Color {
        isSavedFile ? Color.accentColor : Color.secondary
    }

    public static func sidebarBadgeFill(isSavedFile: Bool) -> Color {
        sidebarBadgeText(isSavedFile: isSavedFile).opacity(0.14)
    }

    // MARK: Find bar, palette, banner

    public static let findStatusText = Color.secondary
    public static let findErrorText = Color.red
    public static let optionOnText = Color.white
    public static let optionOnFill = Color.accentColor
    public static let optionOffText = Color.primary

    public static let selectedRowFill = Color.accentColor
    public static let selectedRowText = Color.white
    public static let selectedRowSubtitle = Color.white.opacity(0.8)
    public static let selectedRowShortcut = Color.white.opacity(0.85)
    public static let rowText = Color.primary
    public static let rowSubtitle = Color.secondary
    public static let paletteShadow = Color.black.opacity(0.18)
    public static let paletteScrim = Color.black.opacity(0.001)

    public static let bannerIcon = Color.orange
    public static let bannerTint = Color.orange.opacity(0.12)
}

// MARK: - Themes

/// Colors a theme sets. Nil keeps the macOS color, which is all Graphite does.
public struct Palette: Sendable {
    var editorBackground: UInt32?
    var sidebar: UInt32?
    var text: UInt32?
    var lineNumber: UInt32?
    var lineNumberCurrent: UInt32?
    /// Comments, where the shared syntax color is too faint on this background.
    var comment: UInt32?
}

public enum LightTheme: String, CaseIterable, Identifiable, Sendable {
    case graphite, slate, paper

    public var id: Self { self }

    public var name: String {
        switch self {
        case .graphite: Strings.Settings.themeGraphite
        case .slate: Strings.Settings.themeSlate
        case .paper: Strings.Settings.themePaper
        }
    }

    var palette: Palette {
        switch self {
        case .graphite: Palette(comment: 0x67737F)
        case .slate: Palette(editorBackground: 0xF4F6F9, sidebar: 0xE6EAF0, text: 0x1E2832, lineNumber: 0xA1AAB5, lineNumberCurrent: 0x56616E, comment: 0x66727F)
        case .paper: Palette(editorBackground: 0xFBF8F1, sidebar: 0xF0EBE0, text: 0x2A251F, lineNumber: 0xB9AF9F, lineNumberCurrent: 0x72685B, comment: 0x656C76)
        }
    }
}

public enum DarkTheme: String, CaseIterable, Identifiable, Sendable {
    case graphite, slate, midnight

    public var id: Self { self }

    public var name: String {
        switch self {
        case .graphite: Strings.Settings.themeGraphite
        case .slate: Strings.Settings.themeSlate
        case .midnight: Strings.Settings.themeMidnight
        }
    }

    var palette: Palette {
        switch self {
        case .graphite: Palette()
        case .slate: Palette(editorBackground: 0x2B323C, sidebar: 0x232931, text: 0xDCE2EA, lineNumber: 0x5E6977, lineNumberCurrent: 0xA7B2BF, comment: 0x93A0AD)
        case .midnight: Palette(editorBackground: 0x000000, sidebar: 0x101012, text: 0xE8E8E8, lineNumber: 0x48484D, lineNumberCurrent: 0x9E9EA3)
        }
    }
}

/// The theme for each appearance; the one shown follows light or dark mode.
public struct ThemeChoice: Equatable, Sendable {
    public var light: LightTheme
    public var dark: DarkTheme

    public init(light: LightTheme = .slate, dark: DarkTheme = .slate) {
        self.light = light
        self.dark = dark
    }

    func palette(dark isDark: Bool) -> Palette { isDark ? dark.palette : light.palette }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
