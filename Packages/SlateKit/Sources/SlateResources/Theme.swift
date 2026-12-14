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
    public static var findMatchFill: NSColor { NSColor.systemYellow.withAlphaComponent(0.2) }
    public static var findCurrentMatchFill: NSColor { NSColor.systemOrange.withAlphaComponent(0.42) }
    public static var findCurrentMatchStroke: NSColor { .systemOrange }
    public static var lineNumberText: NSColor { .tertiaryLabelColor }
    public static var lineNumberCurrentText: NSColor { .secondaryLabelColor }

    // MARK: Syntax colors (AppKit), tuned separately for light and dark

    public enum Syntax {
        public static let keyword = adaptive(light: 0xAD3DA4, dark: 0xFF7AB2)
        public static let type = adaptive(light: 0x6C36A9, dark: 0xD0A8FF)
        public static let string = adaptive(light: 0xC41A16, dark: 0xFF8170)
        public static let number = adaptive(light: 0x1C00CF, dark: 0xD9C97C)
        public static let comment = adaptive(light: 0x707F8C, dark: 0x7F8C98)
        public static let key = adaptive(light: 0x0B6E80, dark: 0x6BD3C9)
        public static let tag = adaptive(light: 0x0F68A0, dark: 0x5DD8FF)
        public static let attribute = adaptive(light: 0x8A5A00, dark: 0xFFA14F)
        public static let error = adaptive(light: 0xD12F1B, dark: 0xFF6B5E)
        public static let warning = adaptive(light: 0xB25E00, dark: 0xFFB340)
    }

    private static func adaptive(light: UInt32, dark: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
    }

    // MARK: Window chrome (SwiftUI)

    public static let editorBackgroundColor = Color(nsColor: .textBackgroundColor)
    public static let tabBarBackground = Color.black.opacity(0.12)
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
