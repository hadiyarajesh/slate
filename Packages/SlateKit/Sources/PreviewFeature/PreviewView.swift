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
public struct PreviewView: View {
    private let kind: PreviewKind
    private let revision: Int
    private let text: () -> String
    private let showProblem: (Int) -> Void
    @State private var content: Content?

    /// - Parameters:
    ///   - text: Reads the tab's current text.
    ///   - showProblem: Switches back to the text with the cursor at this UTF-16 offset.
    public init(kind: PreviewKind, revision: Int, text: @escaping () -> String, showProblem: @escaping (Int) -> Void) {
        self.kind = kind
        self.revision = revision
        self.text = text
        self.showProblem = showProblem
    }

    private enum Content: Sendable {
        case markdown(String)
        case json(JSONValue)
        case invalid(JSONError)
    }

    public var body: some View {
        Group {
            switch content {
            case nil:
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            case .markdown(let html):
                MarkdownWebView(html: html)
            case .json(let value):
                JSONTreeView(root: value).id(revision)
            case .invalid(let error):
                InvalidJSONView(error: error) { showProblem(error.offset) }
            }
        }
        .task(id: revision) {
            let text = text()
            let kind = kind
            content = await Task.detached(priority: .userInitiated) { Self.render(text, as: kind) }.value
        }
    }

    nonisolated private static func render(_ text: String, as kind: PreviewKind) -> Content {
        switch kind {
        case .markdown:
            return .markdown(MarkdownHTML.page(for: text))
        case .json:
            do { return .json(try JSON.parse(text)) } catch { return .invalid(error) }
        }
    }
}

private struct InvalidJSONView: View {
    let error: JSONError
    let showProblem: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(.secondary)
            Text(Strings.Preview.invalidJSONTitle)
                .font(.headline)
            Text(Strings.Preview.problemLocation(error.line, error.column, error.message))
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button(Strings.Preview.showProblem, action: showProblem)
                .padding(.top, 6)
        }
        .padding(30)
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
