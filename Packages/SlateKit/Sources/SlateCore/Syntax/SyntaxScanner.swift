import Foundation
import SlateResources

public enum TokenKind: UInt8, Sendable, CaseIterable {
    case keyword, type, string, number, comment, key, tag, attribute
    case heading, emphasis, link, code, annotation, variable
    case logError, logWarning, logInfo, logDebug, timestamp
}

/// A colored run within one line, in UTF-16 offsets from the line start.
public struct SyntaxToken: Equatable, Sendable {
    public var location: Int
    public var length: Int
    public var kind: TokenKind

    public init(location: Int, length: Int, kind: TokenKind) {
        self.location = location
        self.length = length
        self.kind = kind
    }
}

/// What carries over from one line to the next: block comments, triple-quoted strings, template
/// strings, Markdown code fences and HTML tags that span lines. 0 means nothing open.
public typealias LineState = UInt8

enum OpenConstruct {
    static let none: LineState = 0
    static let blockComment: LineState = 1
    static let tripleDouble: LineState = 2
    static let tripleSingle: LineState = 3
    static let template: LineState = 4
    static let fence: LineState = 5
    static let htmlComment: LineState = 6
    static let htmlTag: LineState = 7
}

/// Colors one line at a time. A line is scanned from the state the previous line ended in, so the
/// editor only scans what it shows, plus the lines above it once.
public struct SyntaxScanner: Sendable {
    public let language: SyntaxLanguage
    private let grammar: CodeGrammar?

    public init(language: SyntaxLanguage) {
        self.language = language
        grammar = CodeGrammar.for(language)
    }

    /// Appends the line's tokens to `tokens` and returns the state the next line starts in.
    /// `line` excludes the line break.
    public func scan(_ line: UnsafeBufferPointer<UInt16>, state: LineState, into tokens: inout [SyntaxToken]) -> LineState {
        var scan = LineScan(chars: line, tokens: tokens)
        defer { tokens = scan.tokens }
        switch language {
        case .json: return scan.json(state: state)
        case .markdown: return scan.markdown(state: state)
        case .yaml: return scan.yaml()
        case .html: return scan.html(state: state)
        case .log: return scan.log()
        default: return scan.code(grammar!, state: state)
        }
    }

    /// Convenience for tests: scans lines of `text` in order and returns each line's tokens.
    public func scanLines(_ text: String) -> [[SyntaxToken]] {
        var state = OpenConstruct.none
        return text.components(separatedBy: "\n").map { line in
            let units = Array(line.utf16)
            var tokens: [SyntaxToken] = []
            state = units.withUnsafeBufferPointer { scan($0, state: state, into: &tokens) }
            return tokens
        }
    }
}

// MARK: - Characters

private enum C {
    static let tab: UInt16 = 9, space: UInt16 = 32, bang: UInt16 = 33, dquote: UInt16 = 34, hash: UInt16 = 35
    static let dollar: UInt16 = 36, amp: UInt16 = 38, squote: UInt16 = 39, lparen: UInt16 = 40, rparen: UInt16 = 41
    static let star: UInt16 = 42, plus: UInt16 = 43, comma: UInt16 = 44, minus: UInt16 = 45, dot: UInt16 = 46
    static let slash: UInt16 = 47, zero: UInt16 = 48, nine: UInt16 = 57, colon: UInt16 = 58, semicolon: UInt16 = 59
    static let lt: UInt16 = 60, eq: UInt16 = 61, gt: UInt16 = 62, question: UInt16 = 63, at: UInt16 = 64
    static let A: UInt16 = 65, Z: UInt16 = 90, lbracket: UInt16 = 91, backslash: UInt16 = 92, rbracket: UInt16 = 93
    static let underscore: UInt16 = 95, backtick: UInt16 = 96, a: UInt16 = 97, z: UInt16 = 122
    static let lbrace: UInt16 = 123, pipe: UInt16 = 124, rbrace: UInt16 = 125, tilde: UInt16 = 126

    static func isDigit(_ c: UInt16) -> Bool { c >= zero && c <= nine }
    static func isUpper(_ c: UInt16) -> Bool { c >= A && c <= Z }
    static func isLetter(_ c: UInt16) -> Bool { (c >= A && c <= Z) || (c >= a && c <= z) || c >= 0x80 }
    static func isWord(_ c: UInt16) -> Bool { isLetter(c) || isDigit(c) || c == underscore }
    static func isSpace(_ c: UInt16) -> Bool { c == space || c == tab }
}

// MARK: - Grammars for code

struct CodeGrammar: Sendable {
    var keywords: Set<String>
    var types: Set<String> = []
    var constants: Set<String> = []
    var lineComments: [[UInt16]]
    var blockComment: (open: [UInt16], close: [UInt16])?
    var quotes: [UInt16] = [C.dquote, C.squote]
    var tripleQuotes: [UInt16] = []
    var templates = false
    var caseInsensitive = false
    var annotations = false
    var directives = false
    var shell = false
    var capitalizedTypes = false
    var dollarInIdentifiers = false
    var maxKeywordLength = 0

    static func `for`(_ language: SyntaxLanguage) -> CodeGrammar? {
        var grammar: CodeGrammar
        switch language {
        case .swift: grammar = swift
        case .kotlin: grammar = kotlin
        case .javascript: grammar = javascript
        case .python: grammar = python
        case .sql: grammar = sql
        case .shell: grammar = shell
        default: return nil
        }
        grammar.maxKeywordLength = (grammar.keywords.union(grammar.types).union(grammar.constants)).map(\.utf16.count).max() ?? 0
        return grammar
    }

    private static func words(_ s: String) -> Set<String> { Set(s.split(separator: " ").map(String.init)) }
    private static let slashes = Array("//".utf16)
    private static let block = (open: Array("/*".utf16), close: Array("*/".utf16))

    static let swift = CodeGrammar(
        keywords: words("actor any as associatedtype async await break case catch class continue convenience default defer deinit didSet do dynamic else enum extension fallthrough fileprivate final for func get guard if import in indirect infix init inout internal is isolated lazy let macro mutating nonisolated nonmutating open operator optional override package postfix precedencegroup prefix private protocol public repeat required rethrows return self Self set some static struct subscript super switch throw throws try typealias unowned var weak where while willSet consuming borrowing sending"),
        constants: words("true false nil"),
        lineComments: [slashes], blockComment: block, quotes: [C.dquote], tripleQuotes: [C.dquote],
        annotations: true, directives: true, capitalizedTypes: true
    )

    static let kotlin = CodeGrammar(
        keywords: words("abstract actual annotation as break by catch class companion const constructor continue crossinline data default do else enum expect extends external final finally for fun get if implements import in infix init inline inner instanceof interface internal is lateinit native new noinline object open operator out override package private protected public reified return sealed set static super suspend switch synchronized tailrec this throw throws transient try typealias val value var vararg volatile when where while yield record permits"),
        types: words("boolean byte char double float int long short void"),
        constants: words("true false null"),
        lineComments: [slashes], blockComment: block, tripleQuotes: [C.dquote],
        annotations: true, capitalizedTypes: true
    )

    static let javascript = CodeGrammar(
        keywords: words("abstract as async await break case catch class const constructor continue debugger declare default delete do else enum export extends finally for from function get if implements import in infer instanceof interface is keyof let namespace new of private protected public readonly return satisfies set static super switch this throw try type typeof var void while with yield"),
        types: words("any boolean never number object string symbol unknown bigint"),
        constants: words("true false null undefined NaN Infinity"),
        lineComments: [slashes], blockComment: block, templates: true,
        annotations: true, capitalizedTypes: true, dollarInIdentifiers: true
    )

    static let python = CodeGrammar(
        keywords: words("and as assert async await break class continue def del elif else except finally for from global if import in is lambda match case nonlocal not or pass raise return try while with yield self cls"),
        types: words("bool bytes dict float frozenset int list object set str tuple type"),
        constants: words("True False None"),
        lineComments: [Array("#".utf16)], tripleQuotes: [C.dquote, C.squote],
        annotations: true
    )

    static let sql = CodeGrammar(
        keywords: words("add all alter and any as asc begin between by case check column commit constraint create cross database default delete desc distinct drop else end exists explain foreign from full group having if in index inner insert intersect into is join key left like limit merge not offset on or order outer over partition primary procedure references replace returning right rollback select set table then top transaction trigger truncate union unique update using values view when where window with grant revoke cascade interval filter lateral natural recursive"),
        types: words("bigint binary bit blob boolean bool char date datetime decimal double float int integer json jsonb money numeric real serial bigserial smallint text time timestamp timestamptz uuid varchar count sum avg min max coalesce now"),
        constants: words("null true false"),
        lineComments: [Array("--".utf16)], blockComment: block,
        caseInsensitive: true
    )

    static let shell = CodeGrammar(
        keywords: words("if then else elif fi for while until do done case esac function in return export local readonly declare unset shift source alias exit break continue select time eval exec trap set"),
        types: words("echo printf cd ls grep sed awk cat curl git npm make sudo test read mkdir rm cp mv chmod chown find xargs tee kill"),
        constants: words("true false"),
        lineComments: [Array("#".utf16)],
        shell: true
    )
}

// MARK: - Scanning

private struct LineScan {
    let chars: UnsafeBufferPointer<UInt16>
    var tokens: [SyntaxToken]
    var i = 0

    init(chars: UnsafeBufferPointer<UInt16>, tokens: [SyntaxToken]) {
        self.chars = chars
        self.tokens = tokens
    }

    var count: Int { chars.count }
    var atEnd: Bool { i >= chars.count }
    func at(_ index: Int) -> UInt16 { index < chars.count && index >= 0 ? chars[index] : 0 }

    mutating func emit(_ start: Int, _ end: Int, _ kind: TokenKind) {
        if end > start { tokens.append(SyntaxToken(location: start, length: end - start, kind: kind)) }
    }

    func matches(_ pattern: [UInt16], at index: Int) -> Bool {
        guard index + pattern.count <= chars.count else { return false }
        for (offset, c) in pattern.enumerated() where chars[index + offset] != c { return false }
        return true
    }

    func find(_ pattern: [UInt16], from index: Int) -> Int? {
        var j = index
        while j + pattern.count <= chars.count {
            if matches(pattern, at: j) { return j }
            j += 1
        }
        return nil
    }

    func word(_ start: Int, _ end: Int) -> String {
        String(utf16CodeUnits: chars.baseAddress! + start, count: end - start)
    }

    /// Skips a quoted string starting after its opening quote; returns true if it closed on this line.
    mutating func skipString(quote: UInt16, escapes: Bool = true, doubledQuoteEscapes: Bool = false) -> Bool {
        while i < count {
            let c = chars[i]
            if escapes && c == C.backslash { i += 2; continue }
            if c == quote {
                if doubledQuoteEscapes && at(i + 1) == quote { i += 2; continue }
                i += 1
                return true
            }
            i += 1
        }
        i = count
        return false
    }

    mutating func number() {
        let start = i
        while i < count, C.isWord(chars[i]) || (chars[i] == C.dot && C.isDigit(at(i + 1))) { i += 1 }
        emit(start, i, .number)
    }

    // MARK: Code languages

    mutating func code(_ g: CodeGrammar, state: LineState) -> LineState {
        // Constructs left open by the previous line.
        switch state {
        case OpenConstruct.blockComment:
            guard let close = g.blockComment?.close, let end = find(close, from: 0) else { emit(0, count, .comment); return state }
            i = end + close.count
            emit(0, i, .comment)
        case OpenConstruct.tripleDouble, OpenConstruct.tripleSingle:
            let quote = state == OpenConstruct.tripleDouble ? C.dquote : C.squote
            let triple = [quote, quote, quote]
            guard let end = find(triple, from: 0) else { emit(0, count, .string); return state }
            i = end + 3
            emit(0, i, .string)
        case OpenConstruct.template:
            if !closeTemplate(from: 0) { return state }
        default: break
        }

        while i < count {
            let c = chars[i]
            let start = i

            if C.isSpace(c) { i += 1; continue }

            // Comments
            // In shell, `#` starts a comment only at the start of a word (not in `a#b` or `${#x}`).
            if g.lineComments.contains(where: { matches($0, at: i) }),
               !g.shell || i == 0 || C.isSpace(at(i - 1)) || at(i - 1) == C.semicolon {
                emit(i, count, .comment)
                return OpenConstruct.none
            }
            if let block = g.blockComment, matches(block.open, at: i) {
                if let end = find(block.close, from: i + block.open.count) {
                    i = end + block.close.count
                    emit(start, i, .comment)
                    continue
                }
                emit(start, count, .comment)
                return OpenConstruct.blockComment
            }

            // Strings
            if g.tripleQuotes.contains(c), at(i + 1) == c, at(i + 2) == c {
                let triple = [c, c, c]
                if let end = find(triple, from: i + 3) {
                    i = end + 3
                    emit(start, i, .string)
                    continue
                }
                emit(start, count, .string)
                return c == C.dquote ? OpenConstruct.tripleDouble : OpenConstruct.tripleSingle
            }
            if g.templates && c == C.backtick {
                i += 1
                if !closeTemplate(from: start) { return OpenConstruct.template }
                continue
            }
            if g.quotes.contains(c) {
                i += 1
                let escapes = !(g.shell && c == C.squote) && !g.caseInsensitive
                _ = skipString(quote: c, escapes: escapes, doubledQuoteEscapes: g.caseInsensitive)
                emit(start, i, .string)
                continue
            }

            // Shell variables: $NAME, ${...}, $1, $@
            if g.shell && c == C.dollar {
                i += 1
                if at(i) == C.lbrace {
                    while i < count && chars[i] != C.rbrace { i += 1 }
                    if i < count { i += 1 }
                } else if C.isWord(at(i)) {
                    while i < count && C.isWord(chars[i]) { i += 1 }
                } else if i < count {
                    i += 1
                }
                emit(start, i, .variable)
                continue
            }

            // Attributes and decorators, compiler directives
            if (g.annotations && c == C.at) || (g.directives && c == C.hash), C.isLetter(at(i + 1)) {
                i += 1
                while i < count && C.isWord(chars[i]) { i += 1 }
                emit(start, i, g.directives && c == C.hash ? .keyword : .annotation)
                continue
            }

            if C.isDigit(c) || (c == C.dot && C.isDigit(at(i + 1))) {
                number()
                continue
            }

            if C.isLetter(c) || c == C.underscore || (g.dollarInIdentifiers && c == C.dollar) {
                while i < count, C.isWord(chars[i]) || (g.dollarInIdentifiers && chars[i] == C.dollar) || (g.shell && chars[i] == C.minus && C.isWord(at(i + 1))) {
                    i += 1
                }
                classify(g, start, i)
                continue
            }

            i += 1
        }
        return OpenConstruct.none
    }

    private mutating func classify(_ g: CodeGrammar, _ start: Int, _ end: Int) {
        let length = end - start
        if length <= g.maxKeywordLength {
            var text = word(start, end)
            if g.caseInsensitive { text = text.lowercased() }
            // A shell word is a command only in command position, which this doesn't track; keep
            // common commands colored only at the start of a line.
            if g.keywords.contains(text) { emit(start, end, .keyword); return }
            if g.constants.contains(text) { emit(start, end, .number); return }
            if g.types.contains(text), !g.shell || firstWordOnLine(start) { emit(start, end, .type); return }
        }
        if g.capitalizedTypes, C.isUpper(chars[start]), length > 1 { emit(start, end, .type) }
    }

    private func firstWordOnLine(_ start: Int) -> Bool {
        var j = start - 1
        while j >= 0 && C.isSpace(chars[j]) { j -= 1 }
        return j < 0 || chars[j] == C.pipe || chars[j] == C.semicolon || chars[j] == C.amp || chars[j] == C.lparen
    }

    /// Scans a template string body; `start` is where its color begins. Returns true if it closed.
    private mutating func closeTemplate(from start: Int) -> Bool {
        while i < count {
            if chars[i] == C.backslash { i += 2; continue }
            if chars[i] == C.backtick { i += 1; emit(start, i, .string); return true }
            i += 1
        }
        emit(start, count, .string)
        return false
    }

    // MARK: JSON

    mutating func json(state: LineState) -> LineState {
        if state == OpenConstruct.blockComment {
            guard let end = find(Array("*/".utf16), from: 0) else { emit(0, count, .comment); return state }
            i = end + 2
            emit(0, i, .comment)
        }
        while i < count {
            let c = chars[i]
            let start = i
            if c == C.dquote {
                i += 1
                _ = skipString(quote: C.dquote)
                var j = i
                while j < count && C.isSpace(chars[j]) { j += 1 }
                emit(start, i, at(j) == C.colon ? .key : .string)
                continue
            }
            if C.isDigit(c) || (c == C.minus && C.isDigit(at(i + 1))) {
                i += 1
                while i < count {
                    let d = chars[i]
                    let exponentSign = (d == C.minus || d == C.plus) && (at(i - 1) == 101 || at(i - 1) == 69)
                    guard C.isWord(d) || d == C.dot || exponentSign else { break }
                    i += 1
                }
                emit(start, i, .number)
                continue
            }
            if C.isLetter(c) {
                while i < count && C.isWord(chars[i]) { i += 1 }
                let text = word(start, i)
                if text == "true" || text == "false" || text == "null" { emit(start, i, .keyword) }
                continue
            }
            if c == C.slash && at(i + 1) == C.slash { emit(i, count, .comment); return OpenConstruct.none }
            if c == C.slash && at(i + 1) == C.star {
                if let end = find(Array("*/".utf16), from: i + 2) { i = end + 2; emit(start, i, .comment); continue }
                emit(start, count, .comment)
                return OpenConstruct.blockComment
            }
            i += 1
        }
        return OpenConstruct.none
    }

    // MARK: YAML

    mutating func yaml() -> LineState {
        while i < count && C.isSpace(chars[i]) { i += 1 }
        if matches(Array("---".utf16), at: 0) || matches(Array("...".utf16), at: 0) {
            emit(0, min(3, count), .keyword)
            i = 3
        }
        if at(i) == C.minus && (C.isSpace(at(i + 1)) || i + 1 == count) {
            emit(i, i + 1, .keyword)
            i += 1
            while i < count && C.isSpace(chars[i]) { i += 1 }
        }
        if at(i) == C.hash { emit(i, count, .comment); return OpenConstruct.none }

        // key: value
        let keyStart = i
        var j = i
        var quote: UInt16 = 0
        if at(j) == C.dquote || at(j) == C.squote { quote = at(j); j += 1 }
        while j < count {
            let c = chars[j]
            if quote != 0 {
                if c == quote { quote = 0 }
            } else if c == C.colon && (j + 1 == count || C.isSpace(at(j + 1))) {
                emit(keyStart, j, .key)
                i = j + 1
                break
            } else if c == C.hash && C.isSpace(at(j - 1)) {
                break
            }
            j += 1
        }
        yamlValue()
        return OpenConstruct.none
    }

    private mutating func yamlValue() {
        while i < count && C.isSpace(chars[i]) { i += 1 }
        guard i < count else { return }
        let start = i
        let c = chars[i]
        if c == C.dquote || c == C.squote {
            i += 1
            _ = skipString(quote: c, escapes: c == C.dquote)
            emit(start, i, .string)
        } else if c == C.amp || c == C.star {
            while i < count && !C.isSpace(chars[i]) { i += 1 }
            emit(start, i, .variable)
        } else if c == C.pipe || c == C.gt {
            i += 1
            emit(start, i, .keyword)
        } else {
            var end = i
            while end < count, !(chars[end] == C.hash && C.isSpace(at(end - 1))) { end += 1 }
            var trimmed = end
            while trimmed > i && C.isSpace(chars[trimmed - 1]) { trimmed -= 1 }
            let text = word(i, trimmed).lowercased()
            if ["true", "false", "null", "yes", "no", "on", "off", "~"].contains(text) {
                emit(i, trimmed, .keyword)
            } else if let first = text.utf16.first, C.isDigit(first) || first == C.minus, Double(text) != nil {
                emit(i, trimmed, .number)
            }
            i = end
        }
        while i < count && C.isSpace(chars[i]) { i += 1 }
        if at(i) == C.hash { emit(i, count, .comment) }
    }

    // MARK: Markdown

    mutating func markdown(state: LineState) -> LineState {
        var j = 0
        while j < count && j < 4 && chars[j] == C.space { j += 1 }
        let fence = matches([C.backtick, C.backtick, C.backtick], at: j) || matches([C.tilde, C.tilde, C.tilde], at: j)
        if state == OpenConstruct.fence {
            emit(0, count, .code)
            return fence ? OpenConstruct.none : OpenConstruct.fence
        }
        if fence {
            emit(0, count, .code)
            return OpenConstruct.fence
        }
        if state == OpenConstruct.htmlComment {
            guard let end = find(Array("-->".utf16), from: 0) else { emit(0, count, .comment); return state }
            i = end + 3
            emit(0, i, .comment)
        }

        let c = at(j)
        if c == C.hash {
            var level = j
            while at(level) == C.hash { level += 1 }
            if level - j <= 6 && (level == count || C.isSpace(at(level))) { emit(0, count, .heading); return OpenConstruct.none }
        }
        if c == C.gt { emit(0, count, .comment); return OpenConstruct.none }
        if (c == C.minus || c == C.star || c == C.underscore), isRule(from: j) { emit(0, count, .comment); return OpenConstruct.none }
        if (c == C.minus || c == C.star || c == C.plus), C.isSpace(at(j + 1)) {
            emit(j, j + 1, .keyword)
            i = j + 2
            if at(i) == C.lbracket, at(i + 2) == C.rbracket, at(i + 1) == C.space || at(i + 1) == 120 || at(i + 1) == 88 {
                emit(i, i + 3, .keyword)
                i += 3
            }
        } else if C.isDigit(c) {
            var k = j
            while C.isDigit(at(k)) { k += 1 }
            if (at(k) == C.dot || at(k) == C.rparen) && C.isSpace(at(k + 1)) { emit(j, k + 1, .keyword); i = k + 2 }
        }
        return inlineMarkdown()
    }

    private func isRule(from start: Int) -> Bool {
        let mark = chars[start]
        var marks = 0
        for k in start..<count {
            if chars[k] == mark { marks += 1 } else if !C.isSpace(chars[k]) { return false }
        }
        return marks >= 3
    }

    private mutating func inlineMarkdown() -> LineState {
        while i < count {
            let c = chars[i]
            let start = i
            if c == C.backslash { i += 2; continue }
            if c == C.backtick {
                var ticks = 0
                while at(i) == C.backtick { ticks += 1; i += 1 }
                let closer = [UInt16](repeating: C.backtick, count: ticks)
                if let end = find(closer, from: i) { i = end + ticks; emit(start, i, .code) }
                continue
            }
            if (c == C.star || c == C.underscore), at(i + 1) != C.space, i + 1 < count {
                let double = at(i + 1) == c
                let marker: [UInt16] = double ? [c, c] : [c]
                // Underscores inside words (snake_case) aren't emphasis.
                if c == C.underscore, C.isWord(at(i - 1)) { i += 1; continue }
                if let end = find(marker, from: i + marker.count), end > i + marker.count {
                    i = end + marker.count
                    emit(start, i, .emphasis)
                    continue
                }
                i += marker.count
                continue
            }
            if c == C.lbracket || (c == C.bang && at(i + 1) == C.lbracket) {
                let open = c == C.bang ? i + 1 : i
                if let close = find([C.rbracket], from: open + 1), at(close + 1) == C.lparen, let paren = find([C.rparen], from: close + 2) {
                    i = paren + 1
                    emit(start, i, .link)
                    continue
                }
            }
            if c == C.lt {
                if matches(Array("<!--".utf16), at: i) {
                    if let end = find(Array("-->".utf16), from: i + 4) { i = end + 3; emit(start, i, .comment); continue }
                    emit(start, count, .comment)
                    return OpenConstruct.htmlComment
                }
                if matches(Array("<http".utf16), at: i), let end = find([C.gt], from: i) {
                    i = end + 1
                    emit(start, i, .link)
                    continue
                }
            }
            i += 1
        }
        return OpenConstruct.none
    }

    // MARK: HTML and XML

    mutating func html(state: LineState) -> LineState {
        if state == OpenConstruct.htmlComment {
            guard let end = find(Array("-->".utf16), from: 0) else { emit(0, count, .comment); return state }
            i = end + 3
            emit(0, i, .comment)
        } else if state == OpenConstruct.htmlTag {
            if !tagBody() { return OpenConstruct.htmlTag }
        }
        while i < count {
            let c = chars[i]
            let start = i
            if c == C.lt {
                if matches(Array("<!--".utf16), at: i) {
                    if let end = find(Array("-->".utf16), from: i + 4) { i = end + 3; emit(start, i, .comment); continue }
                    emit(start, count, .comment)
                    return OpenConstruct.htmlComment
                }
                if at(i + 1) == C.bang || at(i + 1) == C.question {
                    let end = find([C.gt], from: i).map { $0 + 1 } ?? count
                    i = end
                    emit(start, end, .annotation)
                    continue
                }
                i += 1
                if at(i) == C.slash { i += 1 }
                if C.isLetter(at(i)) {
                    while i < count, C.isWord(chars[i]) || chars[i] == C.minus || chars[i] == C.colon || chars[i] == C.dot { i += 1 }
                    emit(start, i, .tag)
                    if !tagBody() { return OpenConstruct.htmlTag }
                }
                continue
            }
            if c == C.amp {
                var j = i + 1
                while j < count, C.isWord(chars[j]) || chars[j] == C.hash { j += 1 }
                if at(j) == C.semicolon, j > i + 1 { i = j + 1; emit(start, i, .number); continue }
            }
            i += 1
        }
        return OpenConstruct.none
    }

    /// Attributes up to the end of a tag. Returns false if the tag continues on the next line.
    private mutating func tagBody() -> Bool {
        while i < count {
            let c = chars[i]
            let start = i
            if c == C.gt || (c == C.slash && at(i + 1) == C.gt) || (c == C.question && at(i + 1) == C.gt) {
                i += c == C.gt ? 1 : 2
                emit(start, i, .tag)
                return true
            }
            if c == C.dquote || c == C.squote {
                i += 1
                _ = skipString(quote: c, escapes: false)
                emit(start, i, .string)
                continue
            }
            if C.isLetter(c) || c == C.at || c == C.colon {
                while i < count, C.isWord(chars[i]) || chars[i] == C.minus || chars[i] == C.colon || chars[i] == C.at || chars[i] == C.dot { i += 1 }
                emit(start, i, .attribute)
                continue
            }
            i += 1
        }
        return false
    }

    // MARK: Logs

    mutating func log() -> LineState {
        // Leading timestamp: digits and date/time punctuation, optionally bracketed.
        if C.isDigit(at(0)) || (at(0) == C.lbracket && C.isDigit(at(1))) {
            var j = 0
            var lastSignificant = 0
            while j < count {
                let c = chars[j]
                let timeChar = C.isDigit(c) || c == C.minus || c == C.colon || c == C.dot || c == C.comma || c == C.slash
                    || c == C.plus || c == C.lbracket || c == C.rbracket || c == C.space || c == 84 /* T */ || c == 90 /* Z */
                if !timeChar { break }
                if c == 84 || c == 90, C.isLetter(at(j + 1)) { break }
                if !C.isSpace(c) { lastSignificant = j + 1 }
                j += 1
            }
            if lastSignificant >= 5 { emit(0, lastSignificant, .timestamp); i = lastSignificant }
        }
        while i < count {
            let c = chars[i]
            let start = i
            if C.isUpper(c) && !C.isWord(at(i - 1)) {
                while i < count && C.isUpper(chars[i]) { i += 1 }
                if !C.isWord(at(i)), let kind = Self.logLevels[word(start, i)] { emit(start, i, kind) }
                continue
            }
            if c == C.dquote {
                i += 1
                if skipString(quote: C.dquote) { emit(start, i, .string) }
                continue
            }
            if C.isDigit(c) && !C.isWord(at(i - 1)) && at(i - 1) != C.dot {
                number()
                continue
            }
            if C.isWord(c) {
                while i < count && C.isWord(chars[i]) { i += 1 }
                continue
            }
            i += 1
        }
        return OpenConstruct.none
    }

    private static let logLevels: [String: TokenKind] = [
        "ERROR": .logError, "ERR": .logError, "FATAL": .logError, "CRITICAL": .logError, "CRIT": .logError,
        "SEVERE": .logError, "PANIC": .logError, "EMERG": .logError, "ALERT": .logError,
        "WARN": .logWarning, "WARNING": .logWarning,
        "INFO": .logInfo, "NOTICE": .logInfo,
        "DEBUG": .logDebug, "TRACE": .logDebug, "VERBOSE": .logDebug, "FINE": .logDebug,
    ]
}

extension TokenKind {
    /// The color a token is drawn in.
    public var style: Theme.Syntax {
        switch self {
        case .keyword: .keyword
        case .type, .emphasis: .type
        case .string, .code: .string
        case .number: .number
        case .comment, .logDebug, .timestamp: .comment
        case .key, .logInfo, .link, .variable: .key
        case .tag, .heading: .tag
        case .attribute, .annotation: .attribute
        case .logError: .error
        case .logWarning: .warning
        }
    }
}
