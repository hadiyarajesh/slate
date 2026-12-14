import Foundation
import SlateResources

/// Text tools from the command palette. Each takes the selected text (or the whole tab) and returns
/// its replacement, or throws a message to show when the text can't be converted.
public enum TextTransform: String, CaseIterable, Sendable {
    case formatJSON, minifyJSON
    case sortLines, removeDuplicateLines, reverseLines, trimTrailingWhitespace
    case uppercase, lowercase, titleCase
    case encodeBase64, decodeBase64, encodeURL, decodeURL

    /// The tools in the order menus show them, one group per divider.
    public static let groups: [[TextTransform]] = [
        [.formatJSON, .minifyJSON],
        [.sortLines, .removeDuplicateLines, .reverseLines, .trimTrailingWhitespace],
        [.uppercase, .lowercase, .titleCase],
        [.encodeBase64, .decodeBase64, .encodeURL, .decodeURL],
    ]

    public var isJSONOnly: Bool { self == .formatJSON || self == .minifyJSON }

    public var title: String {
        switch self {
        case .formatJSON: Strings.TextTools.formatJSON
        case .minifyJSON: Strings.TextTools.minifyJSON
        case .sortLines: Strings.TextTools.sortLines
        case .removeDuplicateLines: Strings.TextTools.removeDuplicateLines
        case .reverseLines: Strings.TextTools.reverseLines
        case .trimTrailingWhitespace: Strings.TextTools.trimTrailingWhitespace
        case .uppercase: Strings.TextTools.uppercase
        case .lowercase: Strings.TextTools.lowercase
        case .titleCase: Strings.TextTools.titleCase
        case .encodeBase64: Strings.TextTools.encodeBase64
        case .decodeBase64: Strings.TextTools.decodeBase64
        case .encodeURL: Strings.TextTools.encodeURL
        case .decodeURL: Strings.TextTools.decodeURL
        }
    }

    /// Line tools work on whole lines, so a partial selection grows to the lines it touches.
    public var worksOnWholeLines: Bool {
        switch self {
        case .sortLines, .removeDuplicateLines, .reverseLines, .trimTrailingWhitespace: true
        default: false
        }
    }

    public struct Failure: Error, Equatable {
        public var message: String
        /// For invalid JSON: where in the transformed text the problem is (UTF-16 offset).
        public var offset: Int?
    }

    public func apply(to text: String, indent: String = "  ") throws(Failure) -> String {
        switch self {
        case .formatJSON, .minifyJSON:
            do {
                return self == .formatJSON ? try JSON.format(text, indent: indent) : try JSON.minify(text)
            } catch {
                throw Failure(message: Strings.TextTools.invalidJSON(error.line, error.column, error.message), offset: error.offset)
            }
        case .sortLines:
            return Self.mapLines(text) { $0.sorted { $0.localizedStandardCompare($1) == .orderedAscending } }
        case .removeDuplicateLines:
            return Self.mapLines(text) { lines in
                var seen = Set<Substring>()
                return lines.filter { seen.insert($0).inserted }
            }
        case .reverseLines:
            return Self.mapLines(text) { $0.reversed() }
        case .trimTrailingWhitespace:
            return Self.mapLines(text) { $0.map { line in line[..<(line.lastIndex { $0 != " " && $0 != "\t" }.map(line.index(after:)) ?? line.startIndex)] } }
        case .uppercase: return text.uppercased()
        case .lowercase: return text.lowercased()
        case .titleCase: return text.capitalized
        case .encodeBase64: return Data(text.utf8).base64EncodedString()
        case .decodeBase64:
            let compact = text.filter { !$0.isWhitespace }
            let padded = compact + String(repeating: "=", count: (4 - compact.count % 4) % 4)
            let normal = padded.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
            guard let data = Data(base64Encoded: normal) else { throw Failure(message: Strings.TextTools.notBase64) }
            guard let decoded = String(data: data, encoding: .utf8) else { throw Failure(message: Strings.TextTools.base64NotText) }
            return decoded
        case .encodeURL:
            return text.addingPercentEncoding(withAllowedCharacters: Self.urlUnreserved) ?? text
        case .decodeURL:
            guard let decoded = text.replacingOccurrences(of: "+", with: " ").removingPercentEncoding else {
                throw Failure(message: Strings.TextTools.notURLEncoded)
            }
            return decoded
        }
    }

    /// RFC 3986 unreserved characters; everything else is percent-encoded, as for a query value.
    private static let urlUnreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    /// Applies `transform` to the lines of `text`, keeping a final line break where there was one.
    private static func mapLines(_ text: String, _ transform: ([Substring]) -> [Substring]) -> String {
        let hasFinalBreak = text.hasSuffix("\n")
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        if hasFinalBreak { lines.removeLast() }
        return transform(lines).joined(separator: "\n") + (hasFinalBreak ? "\n" : "")
    }
}
