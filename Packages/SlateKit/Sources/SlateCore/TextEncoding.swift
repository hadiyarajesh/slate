import Foundation
import SlateResources

/// A text encoding plus whether the file carries a byte order mark.
public struct TextEncoding: Hashable, Codable, Sendable {
    public var rawValue: UInt
    public var hasBOM: Bool

    public init(_ encoding: String.Encoding, hasBOM: Bool = false) {
        self.rawValue = encoding.rawValue
        self.hasBOM = hasBOM
    }

    public var encoding: String.Encoding { String.Encoding(rawValue: rawValue) }

    public static let utf8 = TextEncoding(.utf8)

    /// Encodings offered in the status bar menu, in menu order.
    public static let menuChoices: [TextEncoding] = [
        TextEncoding(.utf8),
        TextEncoding(.utf8, hasBOM: true),
        TextEncoding(.utf16LittleEndian, hasBOM: true),
        TextEncoding(.utf16BigEndian, hasBOM: true),
        TextEncoding(.windowsCP1252),
        TextEncoding(.isoLatin1),
        TextEncoding(.macOSRoman),
        TextEncoding(.ascii),
        TextEncoding(.shiftJIS),
    ]

    public var label: String {
        let base: String = switch encoding {
        case .utf8: "UTF-8"
        case .utf16LittleEndian: "UTF-16 LE"
        case .utf16BigEndian: "UTF-16 BE"
        case .utf16: "UTF-16"
        case .utf32LittleEndian: "UTF-32 LE"
        case .utf32BigEndian: "UTF-32 BE"
        case .windowsCP1252: "Windows 1252"
        case .isoLatin1: "ISO Latin 1"
        case .macOSRoman: "Mac Roman"
        case .ascii: "ASCII"
        case .shiftJIS: "Shift JIS"
        default: String.localizedName(of: encoding)
        }
        if hasBOM && encoding == .utf8 { return Strings.StatusBar.withBOM(base) }
        return base
    }

    /// Bytes written before the text when `hasBOM` is set.
    var bom: [UInt8] {
        guard hasBOM else { return [] }
        switch encoding {
        case .utf8: return [0xEF, 0xBB, 0xBF]
        case .utf16LittleEndian: return [0xFF, 0xFE]
        case .utf16BigEndian: return [0xFE, 0xFF]
        case .utf32LittleEndian: return [0xFF, 0xFE, 0x00, 0x00]
        case .utf32BigEndian: return [0x00, 0x00, 0xFE, 0xFF]
        default: return []
        }
    }
}
