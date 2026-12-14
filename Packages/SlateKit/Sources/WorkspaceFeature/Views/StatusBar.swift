import EditorKit
import SlateCore
import SwiftUI
import SlateResources

/// Caret position on the left; indentation, encoding, line endings and file type on the right.
/// The first three open a picker that changes the tab's setting.
struct StatusBar: View {
    let workspace: Workspace
    let document: Document
    let editor: EditorController

    var body: some View {
        HStack(spacing: 2) {
            Text(editor.cursor.summary)
                .monospacedDigit()
            if editor.isLargeFile {
                Text(Strings.StatusBar.largeFileNote)
                    .padding(.leading, 6)
            }
            Spacer(minLength: 12)

            StatusPicker(
                title: document.indentation.label,
                header: Strings.StatusBar.indentationHeader,
                options: Indentation.menuChoices.map { ($0, $0.label) },
                selection: document.indentation
            ) { workspace.setIndentation($0, for: document) }

            StatusPicker(
                title: document.encoding.label,
                header: Strings.StatusBar.encodingHeader,
                options: encodingChoices.map { ($0, $0.label) },
                selection: document.encoding
            ) { workspace.setEncoding($0, for: document) }

            StatusPicker(
                title: document.lineEnding.label,
                header: Strings.StatusBar.lineEndingsHeader,
                options: LineEnding.allCases.map { ($0, $0.menuTitle) },
                selection: document.lineEnding
            ) { workspace.setLineEnding($0, for: document) }

            StatusPicker(
                title: document.language?.displayName ?? document.kindName,
                header: Strings.StatusBar.languageHeader,
                options: [(LanguageChoice.plain, Strings.StatusBar.plainText)] + SyntaxLanguage.allCases.map { (LanguageChoice.language($0), $0.displayName) },
                selection: document.language.map(LanguageChoice.language) ?? .plain
            ) { workspace.setLanguageChoice($0, for: document) }
        }
        .font(.system(size: 11.5))
        .foregroundStyle(.secondary)
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .frame(height: 28)
        .overlay(alignment: .top) { Divider() }
    }

    /// The file's own encoding is always listed, even if it isn't one of the common choices.
    private var encodingChoices: [TextEncoding] {
        TextEncoding.menuChoices.contains(document.encoding) ? TextEncoding.menuChoices : [document.encoding] + TextEncoding.menuChoices
    }
}

/// A status bar item that opens a small popover list. A popover centers on its item, so it stays
/// inside the window even for the items at the right edge, where a menu would run past it.
private struct StatusPicker<Value: Hashable>: View {
    let title: String
    let header: String
    let options: [(Value, String)]
    let selection: Value
    let onSelect: (Value) -> Void

    @State private var isPresented = false
    @State private var isHovering = false

    var body: some View {
        Button { isPresented.toggle() } label: {
            Text(title)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(isHovering || isPresented ? Theme.statusPickerHoverFill : .clear, in: .rect(cornerRadius: 6))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .popover(isPresented: $isPresented, arrowEdge: .top) {
            VStack(alignment: .leading, spacing: 1) {
                Text(header)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.top, 2)
                    .padding(.bottom, 4)
                ForEach(options, id: \.0) { value, label in
                    OptionRow(label: label, isSelected: value == selection) {
                        isPresented = false
                        if value != selection { onSelect(value) }
                    }
                }
            }
            .padding(6)
            .frame(minWidth: 150, alignment: .leading)
        }
    }
}

private struct OptionRow: View {
    let label: String
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .bold))
                    .opacity(isSelected ? 1 : 0)
                    .frame(width: 12)
                Text(label)
                Spacer(minLength: 0)
            }
            .font(.system(size: 13))
            .foregroundStyle(isHovering ? Theme.selectedRowText : Theme.rowText)
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(isHovering ? Theme.selectedRowFill : .clear, in: .rect(cornerRadius: 6))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}
