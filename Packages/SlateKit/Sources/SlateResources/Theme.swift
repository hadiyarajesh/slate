import AppKit
import SwiftUI

/// UI colors used across the editor and its chrome. AppKit surfaces use the `NSColor` values and
/// SwiftUI views use the `Color` ones. The `NSColor` values are computed so they follow appearance changes.
public enum Theme {
    // MARK: Editor (AppKit)

    public static var editorBackground: NSColor { .textBackgroundColor }
    public static var editorText: NSColor { .textColor }
    public static var caret: NSColor { .controlAccentColor }
    public static var currentLineHighlight: NSColor { NSColor.controlAccentColor.withAlphaComponent(0.07) }
    public static var bracketMatchFill: NSColor { NSColor.controlAccentColor.withAlphaComponent(0.12) }
    public static var bracketMatchStroke: NSColor { NSColor.controlAccentColor.withAlphaComponent(0.55) }
    public static var findMatchFill: NSColor { NSColor.systemYellow.withAlphaComponent(0.2) }
    public static var findCurrentMatchFill: NSColor { NSColor.systemOrange.withAlphaComponent(0.42) }
    public static var findCurrentMatchStroke: NSColor { .systemOrange }
    public static var lineNumberText: NSColor { .tertiaryLabelColor }
    public static var lineNumberCurrentText: NSColor { .secondaryLabelColor }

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

        /// One shared instance per style, so equal colors compare equal and attribute runs merge.
        public var color: NSColor { Self.colors[self]! }

        private static let colors: [Syntax: NSColor] = Dictionary(uniqueKeysWithValues: allCases.map { style in
            let hex = style.hex
            return (style, NSColor(name: nil) { appearance in
                let value = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? hex.dark : hex.light
                return NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
                               blue: CGFloat(value & 0xFF) / 255, alpha: 1)
            })
        })

        /// CSS custom properties (`--syntax-keyword` …) for light and dark appearance.
        public static var cssVariables: String {
            func block(_ dark: Bool) -> String {
                allCases.map { "--syntax-\($0.rawValue): #\(String(format: "%06X", dark ? $0.hex.dark : $0.hex.light));" }.joined(separator: " ")
            }
            return ":root { \(block(false)) }\n@media (prefers-color-scheme: dark) { :root { \(block(true)) } }"
        }
    }

    // MARK: Window chrome (SwiftUI)

    public static let editorBackgroundColor = Color(nsColor: .textBackgroundColor)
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
