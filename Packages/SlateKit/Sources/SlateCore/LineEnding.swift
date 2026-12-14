import Foundation
import SlateResources

/// Line ending style of a file. Text is always edited with `\n`; the original style is
/// restored when the file is written back.
public enum LineEnding: String, Codable, Sendable, CaseIterable, Hashable {
    case lf, crlf, cr

    public var sequence: String {
        switch self {
        case .lf: "\n"
        case .crlf: "\r\n"
        case .cr: "\r"
        }
    }

    public var label: String {
        switch self {
        case .lf: "LF"
        case .crlf: "CRLF"
        case .cr: "CR"
        }
    }

    public var menuTitle: String {
        switch self {
        case .lf: Strings.StatusBar.lineEndingLF
        case .crlf: Strings.StatusBar.lineEndingCRLF
        case .cr: Strings.StatusBar.lineEndingCR
        }
    }

    /// Picks the dominant line ending from a sample of the text (first 1 MB of UTF-8).
    /// Text without any line break counts as LF.
    public static func detect(in text: String) -> LineEnding {
        var lf = 0, crlf = 0, cr = 0
        var previousWasCR = false
        var scanned = 0
        for byte in text.utf8 {
            scanned += 1
            if scanned > 1_000_000 { break }
            if byte == 0x0A {
                if previousWasCR { crlf += 1; cr -= 1 } else { lf += 1 }
                previousWasCR = false
            } else if byte == 0x0D {
                cr += 1
                previousWasCR = true
            } else {
                previousWasCR = false
            }
        }
        if crlf >= lf && crlf >= cr && crlf > 0 { return .crlf }
        if cr > lf && cr > 0 { return .cr }
        return .lf
    }

    /// Converts every line break (CRLF, CR or LF) to `\n`.
    public static func normalize(_ text: String) -> String {
        guard containsCarriageReturn(text) else { return text }
        return text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    private static func containsCarriageReturn(_ text: String) -> Bool {
        text.utf8.withContiguousStorageIfAvailable { bytes in
            bytes.baseAddress.map { memchr($0, 0x0D, bytes.count) != nil } ?? false
        } ?? text.utf8.contains(0x0D)
    }

    /// Converts `\n` line breaks to this style.
    public func apply(to text: String) -> String {
        self == .lf ? text : text.replacingOccurrences(of: "\n", with: sequence)
    }
}
