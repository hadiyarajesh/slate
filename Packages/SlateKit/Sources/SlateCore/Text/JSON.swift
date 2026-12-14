import Foundation
import SlateResources

/// A parsed JSON value that keeps keys in their original order and numbers and strings exactly as
/// written, so formatting changes only whitespace. (`JSONSerialization` sorts nothing but loses
/// key order and rewrites numbers.)
public indirect enum JSONValue: Sendable, Equatable {
    case object([(key: String, value: JSONValue)])
    case array([JSONValue])
    /// The text between the quotes, escapes left as written.
    case string(String)
    /// The number as written, e.g. "-12.5e3".
    case number(String)
    case bool(Bool)
    case null

    public static func == (lhs: JSONValue, rhs: JSONValue) -> Bool {
        switch (lhs, rhs) {
        case let (.object(a), .object(b)): a.count == b.count && zip(a, b).allSatisfy { $0.key == $1.key && $0.value == $1.value }
        case let (.array(a), .array(b)): a == b
        case let (.string(a), .string(b)), let (.number(a), .number(b)): a == b
        case let (.bool(a), .bool(b)): a == b
        case (.null, .null): true
        default: false
        }
    }

    /// A string value with its escapes resolved, for display.
    public static func unescape(_ raw: String) -> String {
        guard raw.contains("\\") else { return raw }
        return (try? JSONDecoder().decode(String.self, from: Data("\"\(raw)\"".utf8))) ?? raw
    }
}

public struct JSONError: Error, Equatable, Sendable {
    public var message: String
    /// 1-based line and column of the problem, and its UTF-16 offset in the text.
    public var line: Int
    public var column: Int
    public var offset: Int
}

public enum JSON {
    public static func parse(_ text: String) throws(JSONError) -> JSONValue {
        var parser = Parser(bytes: Array(text.utf8))
        return try parser.document(text: text)
    }

    /// Re-indents JSON, keeping key order, numbers and string escapes as written.
    public static func format(_ text: String, indent: String = "  ") throws(JSONError) -> String {
        var out = ""
        write(try parse(text), indent: indent, level: 0, into: &out)
        return out + (text.hasSuffix("\n") ? "\n" : "")
    }

    public static func minify(_ text: String) throws(JSONError) -> String {
        var out = ""
        write(try parse(text), indent: nil, level: 0, into: &out)
        return out
    }

    /// Writes a value as JSON text; `indent: nil` writes it on one line.
    public static func string(from value: JSONValue, indent: String? = "  ") -> String {
        var out = ""
        write(value, indent: indent, level: 0, into: &out)
        return out
    }

    private static func write(_ value: JSONValue, indent: String?, level: Int, into out: inout String) {
        func newline(_ level: Int) {
            guard let indent else { return }
            out += "\n" + String(repeating: indent, count: level)
        }
        switch value {
        case .object(let members):
            guard !members.isEmpty else { out += "{}"; return }
            out += "{"
            for (i, member) in members.enumerated() {
                newline(level + 1)
                out += "\"\(member.key)\":" + (indent == nil ? "" : " ")
                write(member.value, indent: indent, level: level + 1, into: &out)
                if i < members.count - 1 { out += "," }
            }
            newline(level)
            out += "}"
        case .array(let items):
            guard !items.isEmpty else { out += "[]"; return }
            out += "["
            for (i, item) in items.enumerated() {
                newline(level + 1)
                write(item, indent: indent, level: level + 1, into: &out)
                if i < items.count - 1 { out += "," }
            }
            newline(level)
            out += "]"
        case .string(let raw): out += "\"\(raw)\""
        case .number(let raw): out += raw
        case .bool(let value): out += value ? "true" : "false"
        case .null: out += "null"
        }
    }

    // MARK: Parser

    private struct Parser {
        let bytes: [UInt8]
        var i = 0
        var depth = 0

        mutating func document(text: String) throws(JSONError) -> JSONValue {
            do {
                skipWhitespace()
                let value = try parseValue()
                skipWhitespace()
                if i < bytes.count { throw fail(Strings.JSONProblem.unexpectedText) }
                return value
            } catch let error as Failure {
                throw Self.locate(error, in: text, bytes: bytes)
            } catch {
                throw JSONError(message: "\(error)", line: 1, column: 1, offset: 0)
            }
        }

        struct Failure: Error { var message: String; var byteOffset: Int }

        func fail(_ message: String) -> Failure { Failure(message: message, byteOffset: i) }

        mutating func skipWhitespace() {
            while i < bytes.count {
                switch bytes[i] {
                case 0x20, 0x09, 0x0A, 0x0D: i += 1
                case 0x2F where i + 1 < bytes.count && bytes[i + 1] == 0x2F:  // // comment (JSONC)
                    while i < bytes.count && bytes[i] != 0x0A { i += 1 }
                case 0x2F where i + 1 < bytes.count && bytes[i + 1] == 0x2A:  // /* comment */
                    i += 2
                    while i + 1 < bytes.count && !(bytes[i] == 0x2A && bytes[i + 1] == 0x2F) { i += 1 }
                    i = min(bytes.count, i + 2)
                default: return
                }
            }
        }

        mutating func parseValue() throws -> JSONValue {
            guard i < bytes.count else { throw fail(Strings.JSONProblem.endedExpectingValue) }
            switch bytes[i] {
            case UInt8(ascii: "{"): return try parseObject()
            case UInt8(ascii: "["): return try parseArray()
            case UInt8(ascii: "\""): return .string(try parseString())
            case UInt8(ascii: "t"): try expectWord("true"); return .bool(true)
            case UInt8(ascii: "f"): try expectWord("false"); return .bool(false)
            case UInt8(ascii: "n"): try expectWord("null"); return .null
            case UInt8(ascii: "-"), UInt8(ascii: "0")...UInt8(ascii: "9"): return .number(try parseNumber())
            default: throw fail(Strings.JSONProblem.expectedValue)
            }
        }

        mutating func parseObject() throws -> JSONValue {
            depth += 1
            defer { depth -= 1 }
            if depth > 512 { throw fail(Strings.JSONProblem.nestedTooDeeply) }
            i += 1
            var members: [(key: String, value: JSONValue)] = []
            skipWhitespace()
            if i < bytes.count && bytes[i] == UInt8(ascii: "}") { i += 1; return .object(members) }
            while true {
                skipWhitespace()
                guard i < bytes.count, bytes[i] == UInt8(ascii: "\"") else { throw fail(Strings.JSONProblem.expectedKey) }
                let key = try parseString()
                skipWhitespace()
                guard i < bytes.count, bytes[i] == UInt8(ascii: ":") else { throw fail(Strings.JSONProblem.expectedColon) }
                i += 1
                skipWhitespace()
                members.append((key, try parseValue()))
                let valueEnd = i
                skipWhitespace()
                guard i < bytes.count else { throw fail(Strings.JSONProblem.endedInObject) }
                if bytes[i] == UInt8(ascii: ",") {
                    let comma = i
                    i += 1
                    skipWhitespace()
                    // Point at the comma itself, which may be lines above the closing bracket.
                    if i < bytes.count && bytes[i] == UInt8(ascii: "}") {
                        throw Failure(message: Strings.JSONProblem.trailingCommaObject, byteOffset: comma)
                    }
                    continue
                }
                if bytes[i] == UInt8(ascii: "}") { i += 1; return .object(members) }
                // The comma belongs right after the value, not at the next token (often a line below).
                throw Failure(message: Strings.JSONProblem.expectedObjectSeparator, byteOffset: valueEnd)
            }
        }

        mutating func parseArray() throws -> JSONValue {
            depth += 1
            defer { depth -= 1 }
            if depth > 512 { throw fail(Strings.JSONProblem.nestedTooDeeply) }
            i += 1
            var items: [JSONValue] = []
            skipWhitespace()
            if i < bytes.count && bytes[i] == UInt8(ascii: "]") { i += 1; return .array(items) }
            while true {
                skipWhitespace()
                items.append(try parseValue())
                let valueEnd = i
                skipWhitespace()
                guard i < bytes.count else { throw fail(Strings.JSONProblem.endedInArray) }
                if bytes[i] == UInt8(ascii: ",") {
                    let comma = i
                    i += 1
                    skipWhitespace()
                    // Point at the comma itself, which may be lines above the closing bracket.
                    if i < bytes.count && bytes[i] == UInt8(ascii: "]") {
                        throw Failure(message: Strings.JSONProblem.trailingCommaArray, byteOffset: comma)
                    }
                    continue
                }
                if bytes[i] == UInt8(ascii: "]") { i += 1; return .array(items) }
                // The comma belongs right after the value, not at the next token (often a line below).
                throw Failure(message: Strings.JSONProblem.expectedArraySeparator, byteOffset: valueEnd)
            }
        }

        /// Returns the raw text between the quotes.
        mutating func parseString() throws -> String {
            let start = i
            i += 1
            while i < bytes.count {
                let c = bytes[i]
                if c == UInt8(ascii: "\"") {
                    i += 1
                    return String(decoding: bytes[(start + 1)..<(i - 1)], as: UTF8.self)
                }
                if c == UInt8(ascii: "\\") {
                    i += 2
                    continue
                }
                if c == 0x0A { throw fail(Strings.JSONProblem.stringSpansLines) }
                i += 1
            }
            i = start
            throw fail(Strings.JSONProblem.unclosedString)
        }

        mutating func parseNumber() throws -> String {
            let start = i
            if bytes[i] == UInt8(ascii: "-") { i += 1 }
            func digits() { while i < bytes.count, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(bytes[i]) { i += 1 } }
            let intStart = i
            digits()
            if i == intStart { throw fail(Strings.JSONProblem.expectedDigit) }
            if i < bytes.count, bytes[i] == UInt8(ascii: ".") {
                i += 1
                let fraction = i
                digits()
                if i == fraction { throw fail(Strings.JSONProblem.expectedFraction) }
            }
            if i < bytes.count, bytes[i] == UInt8(ascii: "e") || bytes[i] == UInt8(ascii: "E") {
                i += 1
                if i < bytes.count, bytes[i] == UInt8(ascii: "+") || bytes[i] == UInt8(ascii: "-") { i += 1 }
                let exponent = i
                digits()
                if i == exponent { throw fail(Strings.JSONProblem.expectedExponent) }
            }
            return String(decoding: bytes[start..<i], as: UTF8.self)
        }

        mutating func expectWord(_ word: String) throws {
            let utf8 = Array(word.utf8)
            guard i + utf8.count <= bytes.count, Array(bytes[i..<(i + utf8.count)]) == utf8 else {
                throw fail(Strings.JSONProblem.expectedValue)
            }
            i += utf8.count
        }

        /// Turns a byte offset into a line, column and UTF-16 offset in the original text.
        static func locate(_ failure: Failure, in text: String, bytes: [UInt8]) -> JSONError {
            let end = min(failure.byteOffset, bytes.count)
            var line = 1
            var lineStart = 0
            for index in 0..<end where bytes[index] == 0x0A {
                line += 1
                lineStart = index + 1
            }
            let utf8 = text.utf8
            let lineStartIndex = utf8.index(utf8.startIndex, offsetBy: lineStart)
            let failIndex = utf8.index(utf8.startIndex, offsetBy: end)
            let column = text[lineStartIndex..<failIndex].count + 1
            let offset = text.utf16.distance(from: text.startIndex, to: failIndex)
            return JSONError(message: failure.message, line: line, column: column, offset: offset)
        }
    }
}
