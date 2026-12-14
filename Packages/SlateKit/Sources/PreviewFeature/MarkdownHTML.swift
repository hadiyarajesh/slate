import Foundation
import Markdown
import SlateCore
import SlateResources

/// Renders Markdown (GitHub flavor) to a self-contained HTML page. swift-markdown parses; this
/// writes the HTML, because its own HTMLFormatter doesn't escape text (`<div>` in a code block
/// would vanish).
///
/// The preview loads nothing from the network or disk, so images show as a labeled placeholder
/// instead of a broken image. Raw HTML in the Markdown is kept; scripts don't run.
nonisolated enum MarkdownHTML {
    static func page(for markdown: String, fontSize: CGFloat = 13) -> String {
        var writer = Writer()
        writer.visit(Document(parsing: markdown))
        return """
        <!DOCTYPE html>
        <html><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
        <style>:root { --font-size: \(Int((fontSize + 1).rounded()))px; }
        \(Theme.Syntax.cssVariables)
        \(stylesheet)</style></head>
        <body><article>\(writer.result)</article></body></html>
        """
    }

    static func escape(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.utf8.count)
        for character in text {
            switch character {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            default: out.append(character)
            }
        }
        return out
    }

    private struct Writer: MarkupWalker {
        var result = ""
        private var usedAnchors: [String: Int] = [:]
        private var tableAlignments: [Table.ColumnAlignment?] = []
        private var inTableHead = false
        private var cellIndex = 0

        mutating func defaultVisit(_ markup: any Markup) { descendInto(markup) }

        mutating func visitParagraph(_ paragraph: Paragraph) {
            // Inside a tight list item, a paragraph is just the item's text.
            if paragraph.parent is ListItem, let list = paragraph.parent?.parent as? ListItemContainer, Self.isTight(list) {
                descendInto(paragraph)
                return
            }
            result += "<p>"
            descendInto(paragraph)
            result += "</p>\n"
        }

        /// CommonMark calls a list loose when a blank line separates its items; loose items get
        /// paragraph spacing.
        private static func isTight(_ list: any ListItemContainer) -> Bool {
            let items = Array(list.listItems)
            for (item, next) in zip(items, items.dropFirst()) {
                guard let end = item.range?.upperBound.line, let start = next.range?.lowerBound.line else { continue }
                if start > end + 1 { return false }
            }
            return true
        }

        mutating func visitHeading(_ heading: Heading) {
            let anchor = anchor(for: heading.plainText)
            result += "<h\(heading.level) id=\"\(anchor)\">"
            descendInto(heading)
            result += "</h\(heading.level)>\n"
        }

        mutating func visitBlockQuote(_ blockQuote: BlockQuote) {
            result += "<blockquote>\n"
            descendInto(blockQuote)
            result += "</blockquote>\n"
        }

        mutating func visitCodeBlock(_ codeBlock: CodeBlock) {
            let info = codeBlock.language?.lowercased() ?? ""
            result += "<pre><code>\(CodeColoring.html(codeBlock.code, language: CodeColoring.language(named: info)))</code></pre>\n"
        }

        mutating func visitThematicBreak(_ thematicBreak: ThematicBreak) { result += "<hr>\n" }

        mutating func visitHTMLBlock(_ html: HTMLBlock) { result += html.rawHTML }

        mutating func visitInlineHTML(_ inlineHTML: InlineHTML) { result += inlineHTML.rawHTML }

        mutating func visitOrderedList(_ orderedList: OrderedList) {
            let start = orderedList.startIndex == 1 ? "" : " start=\"\(orderedList.startIndex)\""
            result += "<ol\(start)>\n"
            descendInto(orderedList)
            result += "</ol>\n"
        }

        mutating func visitUnorderedList(_ unorderedList: UnorderedList) {
            let isTaskList = unorderedList.listItems.contains { $0.checkbox != nil }
            result += isTaskList ? "<ul class=\"tasks\">\n" : "<ul>\n"
            descendInto(unorderedList)
            result += "</ul>\n"
        }

        mutating func visitListItem(_ listItem: ListItem) {
            result += "<li>"
            if let checkbox = listItem.checkbox {
                result += "<input type=\"checkbox\" disabled\(checkbox == .checked ? " checked" : "")> "
            }
            descendInto(listItem)
            result += "</li>\n"
        }

        mutating func visitTable(_ table: Table) {
            tableAlignments = table.columnAlignments
            result += "<table>\n"
            descendInto(table)
            result += "</table>\n"
        }

        mutating func visitTableHead(_ tableHead: Table.Head) {
            inTableHead = true
            result += "<thead><tr>"
            cellIndex = 0
            descendInto(tableHead)
            result += "</tr></thead>\n<tbody>\n"
            inTableHead = false
        }

        mutating func visitTableBody(_ tableBody: Table.Body) {
            descendInto(tableBody)
            result += "</tbody>\n"
        }

        mutating func visitTableRow(_ tableRow: Table.Row) {
            result += "<tr>"
            cellIndex = 0
            descendInto(tableRow)
            result += "</tr>\n"
        }

        mutating func visitTableCell(_ tableCell: Table.Cell) {
            let tag = inTableHead ? "th" : "td"
            var align = ""
            if cellIndex < tableAlignments.count, let alignment = tableAlignments[cellIndex] {
                switch alignment {
                case .left: align = " style=\"text-align:left\""
                case .center: align = " style=\"text-align:center\""
                case .right: align = " style=\"text-align:right\""
                }
            }
            result += "<\(tag)\(align)>"
            descendInto(tableCell)
            result += "</\(tag)>"
            cellIndex += 1
        }

        mutating func visitText(_ text: Markdown.Text) { result += escape(text.string) }

        mutating func visitInlineCode(_ inlineCode: InlineCode) { result += "<code>\(escape(inlineCode.code))</code>" }

        mutating func visitEmphasis(_ emphasis: Emphasis) { wrap("em", emphasis) }

        mutating func visitStrong(_ strong: Strong) { wrap("strong", strong) }

        mutating func visitStrikethrough(_ strikethrough: Strikethrough) { wrap("del", strikethrough) }

        mutating func visitSoftBreak(_ softBreak: SoftBreak) { result += "\n" }

        mutating func visitLineBreak(_ lineBreak: LineBreak) { result += "<br>\n" }

        mutating func visitLink(_ link: Markdown.Link) {
            result += "<a href=\"\(escape(link.destination ?? ""))\" title=\"\(escape(link.destination ?? ""))\">"
            descendInto(link)
            result += "</a>"
        }

        mutating func visitImage(_ image: Markdown.Image) {
            let label = image.plainText.isEmpty ? (image.source as NSString?)?.lastPathComponent ?? "" : image.plainText
            result += "<span class=\"image\" title=\"\(escape(image.source ?? ""))\">\(escape(label))</span>"
        }

        private mutating func wrap(_ tag: String, _ markup: any Markup) {
            result += "<\(tag)>"
            descendInto(markup)
            result += "</\(tag)>"
        }

        /// GitHub-style heading anchors, so `[Setup](#setup)` links work.
        private mutating func anchor(for title: String) -> String {
            let slug = title.lowercased().compactMap { character -> String? in
                if character.isLetter || character.isNumber || character == "-" || character == "_" { return String(character) }
                if character == " " { return "-" }
                return nil
            }.joined()
            let count = usedAnchors[slug, default: 0]
            usedAnchors[slug] = count + 1
            return escape(count == 0 ? slug : "\(slug)-\(count)")
        }
    }

    private static let stylesheet = """
    :root { color-scheme: light dark; --text: #1d1d1f; --muted: #6e6e73; --line: rgba(0,0,0,.1);
      --code-bg: rgba(0,0,0,.045); --link: #0068da; --chip: rgba(0,0,0,.06); }
    @media (prefers-color-scheme: dark) { :root { --text: #e8e8ea; --muted: #98989d; --line: rgba(255,255,255,.12);
      --code-bg: rgba(255,255,255,.06); --link: #5aa9ff; --chip: rgba(255,255,255,.08); } }
    html { background: transparent; }
    body { margin: 0; font: var(--font-size)/1.6 -apple-system, BlinkMacSystemFont, sans-serif; color: var(--text);
      -webkit-font-smoothing: antialiased; }
    article { max-width: 760px; margin: 0 auto; padding: 28px 36px 64px; }
    h1, h2, h3, h4, h5, h6 { line-height: 1.25; margin: 1.6em 0 .6em; font-weight: 650; }
    h1 { font-size: 1.9em; } h2 { font-size: 1.45em; } h3 { font-size: 1.2em; } h4, h5, h6 { font-size: 1em; }
    h1, h2 { padding-bottom: .3em; border-bottom: 1px solid var(--line); }
    article > :first-child { margin-top: 0; }
    p, ul, ol, blockquote, pre, table { margin: 0 0 1em; }
    a { color: var(--link); text-decoration: none; } a:hover { text-decoration: underline; }
    code { font: 12.5px/1.5 ui-monospace, "SF Mono", Menlo, monospace; background: var(--code-bg);
      padding: .15em .35em; border-radius: 5px; }
    pre { background: var(--code-bg); padding: 12px 14px; border-radius: 8px; overflow-x: auto; }
    pre code { background: none; padding: 0; }
    blockquote { margin-left: 0; padding: 0 1em; color: var(--muted); border-left: 3px solid var(--line); }
    ul, ol { padding-left: 1.6em; } li + li { margin-top: .2em; }
    li > ul, li > ol { margin: .2em 0 0; }
    ul.tasks { list-style: none; padding-left: .4em; }
    ul.tasks input { margin: 0 .4em 0 0; vertical-align: -1px; }
    hr { border: 0; border-top: 1px solid var(--line); margin: 1.6em 0; }
    table { border-collapse: collapse; display: block; overflow-x: auto; }
    th, td { border: 1px solid var(--line); padding: 6px 12px; }
    th { font-weight: 600; background: var(--code-bg); }
    .image { display: inline-block; font-size: .85em; color: var(--muted); background: var(--chip);
      padding: .1em .5em; border-radius: 5px; }
    .image::before { content: "▧ "; }
    \(Theme.Syntax.allCases.map { ".\($0.rawValue) { color: var(--syntax-\($0.rawValue)); }" }.joined(separator: "\n"))
    """
}

/// Colors code in the preview with the editor's scanners.
nonisolated enum CodeColoring {
    static func language(named name: String) -> SyntaxLanguage? {
        guard !name.isEmpty else { return nil }
        let first = name.split(whereSeparator: { $0 == " " || $0 == "," || $0 == "{" }).first.map(String.init) ?? name
        if let language = SyntaxLanguage(rawValue: first) { return language }
        let aliases: [String: SyntaxLanguage] = ["sh": .shell, "bash": .shell, "zsh": .shell, "console": .shell,
                                                 "js": .javascript, "jsx": .javascript, "ts": .javascript, "typescript": .javascript,
                                                 "tsx": .javascript, "py": .python, "yml": .yaml, "kt": .kotlin, "java": .kotlin,
                                                 "md": .markdown, "xml": .html, "jsonc": .json]
        return aliases[first] ?? SyntaxLanguage.forFileName("file.\(first)")
    }

    static func html(_ code: String, language: SyntaxLanguage?) -> String {
        let code = code.hasSuffix("\n") ? String(code.dropLast()) : code
        guard let language else { return MarkdownHTML.escape(code) }
        let scanner = SyntaxScanner(language: language)
        var state: LineState = 0
        var tokens: [SyntaxToken] = []
        var lines: [String] = []
        for line in code.split(separator: "\n", omittingEmptySubsequences: false) {
            let units = Array(line.utf16)
            tokens.removeAll(keepingCapacity: true)
            state = units.withUnsafeBufferPointer { scanner.scan($0, state: state, into: &tokens) }
            var out = ""
            var position = 0
            func text(_ range: Range<Int>) -> String {
                MarkdownHTML.escape(String(decoding: units[range], as: UTF16.self))
            }
            for token in tokens where token.location >= position {
                let end = min(token.location + token.length, units.count)
                out += text(position..<token.location)
                out += "<span class=\"\(token.kind.style.rawValue)\">\(text(token.location..<end))</span>"
                position = end
            }
            out += text(position..<units.count)
            lines.append(out)
        }
        return lines.joined(separator: "\n")
    }
}
