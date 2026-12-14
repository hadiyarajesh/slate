import SlateCore
import SlateResources
import SwiftUI

/// What a tab can be previewed as.
public enum PreviewKind: Sendable {
    case json, markdown

    public init?(_ language: SyntaxLanguage?) {
        switch language {
        case .json: self = .json
        case .markdown: self = .markdown
        default: return nil
        }
    }
}

/// The rendered side of the Raw | Preview switch. Parsing runs off the main thread; `revision`
/// changes whenever the text should be read again.
///
/// Every state sits in a scroll view, like the text it replaces. The window's toolbar draws its
/// background differently over content that doesn't scroll, so a plain view here made the whole
/// top bar flash on every switch.
public struct PreviewView: View {
    private let kind: PreviewKind
    private let revision: Int
    private let fontSize: CGFloat
    private let text: () -> String
    private let showProblem: (Int) -> Void
    @State private var content: Content?
    @State private var showsSpinner = false

    /// - Parameters:
    ///   - fontSize: The editor's font size, so zooming applies to the preview too.
    ///   - text: Reads the tab's current text.
    ///   - showProblem: Switches back to the text with the cursor at this UTF-16 offset.
    public init(kind: PreviewKind, revision: Int, fontSize: CGFloat, text: @escaping () -> String, showProblem: @escaping (Int) -> Void) {
        self.kind = kind
        self.revision = revision
        self.fontSize = fontSize
        self.text = text
        self.showProblem = showProblem
    }

    private enum Content: Sendable {
        case markdown(String, fontSize: CGFloat)
        case json(JSONValue)
        case invalid(JSONError, JSONExcerpt)
    }

    public var body: some View {
        Group {
            switch content {
            case nil:
                FillingScrollView {
                    if showsSpinner { ProgressView().controlSize(.small) }
                }
                .task {
                    // Most previews are ready at once; only a slow one shows a spinner.
                    try? await Task.sleep(for: .milliseconds(300))
                    showsSpinner = true
                }
            case .markdown(let html, _):
                MarkdownWebView(html: html)
            case .json(let value):
                JSONTreeView(root: value, fontSize: fontSize).id("\(revision)-\(fontSize)")
            case .invalid(let error, let excerpt):
                FillingScrollView {
                    InvalidJSONView(error: error, excerpt: excerpt, fontSize: fontSize) { showProblem(error.offset) }
                }
            }
        }
        .task(id: "\(revision)-\(fontSize)") {
            let text = text()
            let kind = kind
            let fontSize = fontSize
            content = await Task.detached(priority: .userInitiated) { Self.render(text, as: kind, fontSize: fontSize) }.value
        }
    }

    nonisolated private static func render(_ text: String, as kind: PreviewKind, fontSize: CGFloat) -> Content {
        switch kind {
        case .markdown:
            return .markdown(MarkdownHTML.page(for: text, fontSize: fontSize), fontSize: fontSize)
        case .json:
            do { return .json(try JSON.parse(text)) } catch {
                return .invalid(error, JSONExcerpt(text: text as NSString, error: error))
            }
        }
    }
}

/// A scroll view whose content fills it and sits in the middle when it is shorter.
private struct FillingScrollView<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                content
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

/// The lines around a JSON error, to show the problem in place.
nonisolated struct JSONExcerpt: Sendable {
    struct Line: Sendable, Identifiable {
        let number: Int
        let text: String
        /// The problem's position in `text`, on the line with the error.
        let marker: Int?
        var id: Int { number }
    }

    let lines: [Line]

    init(text: NSString, error: JSONError, context: Int = 2, maxLength: Int = 100) {
        let errorOffset = min(error.offset, text.length)
        let errorLine = text.lineRange(for: NSRange(location: errorOffset, length: 0))
        // Walk back to the first line of context.
        var start = errorLine.location
        for _ in 0..<context where start > 0 {
            start = text.lineRange(for: NSRange(location: start - 1, length: 0)).location
        }
        // Number the first line shown from the error's line.
        var before = 0
        var scan = start
        while scan < errorLine.location {
            scan = NSMaxRange(text.lineRange(for: NSRange(location: scan, length: 0)))
            before += 1
        }
        var lines: [Line] = []
        var number = error.line - before
        var location = start
        var count = 0
        while location <= text.length, count < before + 1 + context {
            let range = text.lineRange(for: NSRange(location: location, length: 0))
            var content = text.substring(with: range)
            while let last = content.unicodeScalars.last, CharacterSet.newlines.contains(last) {
                content.unicodeScalars.removeLast()
            }
            var marker: Int? = nil
            if range.location == errorLine.location {
                marker = text.substring(with: NSRange(location: range.location, length: errorOffset - range.location)).count
            }
            // Keep long lines short, and the problem inside what is shown.
            if content.count > maxLength {
                let from = max(0, min((marker ?? 0) - maxLength / 2, content.count - maxLength))
                let startIndex = content.index(content.startIndex, offsetBy: from)
                let endIndex = content.index(startIndex, offsetBy: maxLength)
                content = (from > 0 ? "…" : "") + content[startIndex..<endIndex] + "…"
                if let current = marker { marker = current - from + (from > 0 ? 1 : 0) }
            }
            lines.append(Line(number: number, text: content, marker: marker))
            number += 1
            count += 1
            if NSMaxRange(range) >= text.length { break }
            location = NSMaxRange(range)
        }
        self.lines = lines
    }
}

private struct InvalidJSONView: View {
    let error: JSONError
    let excerpt: JSONExcerpt
    let fontSize: CGFloat
    let showProblem: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 6) {
                Label(Strings.Preview.invalidJSONTitle, systemImage: "exclamationmark.triangle.fill")
                    .font(.headline)
                    .symbolRenderingMode(.multicolor)
                Text(Strings.Preview.problemLocation(error.line, error.column, error.message))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            if !excerpt.lines.isEmpty {
                excerptView
            }
            Button(Strings.Preview.showProblem, action: showProblem)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
        }
        .padding(30)
        .frame(maxWidth: 720)
    }

    private var excerptView: some View {
        let digits = String(excerpt.lines.last?.number ?? 0).count
        let font = Font.system(size: max(11, fontSize - 1), design: .monospaced)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(excerpt.lines) { line in
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text(String(line.number).leftPadded(to: digits))
                        .foregroundStyle(line.marker == nil ? .tertiary : .secondary)
                    Text(highlighted(line))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .font(font)
                .padding(.horizontal, 14)
                .padding(.vertical, 3)
                .background(line.marker == nil ? Color.clear : Theme.errorLineFill)
            }
        }
        .padding(.vertical, 8)
        .background(Theme.excerptFill, in: .rect(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.tabDivider))
        .textSelection(.enabled)
    }

    /// The line's text with the character at the problem marked.
    private func highlighted(_ line: JSONExcerpt.Line) -> AttributedString {
        // An empty line still needs a character, or its row comes out a different height.
        var text = AttributedString(line.text.isEmpty ? " " : line.text)
        guard let marker = line.marker else { return text }
        let characters = text.characters
        let index = characters.index(characters.startIndex, offsetBy: min(marker, max(0, characters.count - 1)))
        let next = characters.index(after: index)
        text[index..<next].backgroundColor = Theme.errorMarkFill
        text[index..<next].foregroundColor = Theme.errorMarkText
        return text
    }
}

private extension String {
    func leftPadded(to width: Int) -> String {
        String(repeating: " ", count: max(0, width - count)) + self
    }
}
