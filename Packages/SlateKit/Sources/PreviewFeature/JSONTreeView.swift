import AppKit
import SlateCore
import SlateResources
import SwiftUI

/// A node of the JSON tree. Children are built the first time a row is expanded, so a large file
/// costs only what is on screen.
final class JSONNode {
    let key: String?
    /// Array positions are drawn quieter than object keys.
    let isIndex: Bool
    let value: JSONValue

    init(key: String?, isIndex: Bool = false, value: JSONValue) {
        self.key = key
        self.isIndex = isIndex
        self.value = value
    }

    private(set) lazy var children: [JSONNode] = switch value {
    case .object(let members): members.map { JSONNode(key: JSONValue.unescape($0.key), value: $0.value) }
    case .array(let items): items.enumerated().map { JSONNode(key: String($0.offset), isIndex: true, value: $0.element) }
    default: []
    }

    var isContainer: Bool {
        switch value {
        case .object(let members): !members.isEmpty
        case .array(let items): !items.isEmpty
        default: false
        }
    }
}

/// Collapsible JSON tree. Option-click a disclosure triangle to open everything below it; ⌘C
/// copies the selected value as JSON.
struct JSONTreeView: NSViewRepresentable {
    let root: JSONValue
    /// The editor's font size; the parent rebuilds the view when it changes.
    var fontSize: CGFloat = 13

    func makeCoordinator() -> Coordinator { Coordinator(fontSize: fontSize) }

    func makeNSView(context: Context) -> NSScrollView {
        let outline = CopyingOutlineView()
        let column = NSTableColumn(identifier: .init("value"))
        column.resizingMask = .autoresizingMask
        outline.addTableColumn(column)
        outline.outlineTableColumn = column
        outline.headerView = nil
        outline.style = .plain
        outline.rowSizeStyle = .custom
        outline.rowHeight = ceil(fontSize * 1.75)
        outline.intercellSpacing = NSSize(width: 3, height: 0)
        outline.menu = Self.contextMenu()
        outline.indentationPerLevel = 16
        outline.backgroundColor = .clear
        outline.usesAlternatingRowBackgroundColors = false
        outline.allowsEmptySelection = true
        outline.dataSource = context.coordinator
        outline.delegate = context.coordinator
        outline.columnAutoresizingStyle = .uniformColumnAutoresizingStyle

        let scrollView = NSScrollView()
        scrollView.documentView = outline
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        // Otherwise AppKit replaces these insets with its own, and the first row touches the title.
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.contentInsets = NSEdgeInsets(top: 10, left: 8, bottom: 10, right: 8)
        context.coordinator.show(root, in: outline)
        return scrollView
    }

    private static func contextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: Strings.Preview.copyValue, action: #selector(CopyingOutlineView.copyClicked(_:)), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: Strings.Preview.expandAll, action: #selector(CopyingOutlineView.expandAllClicked(_:)), keyEquivalent: "")
        menu.addItem(withTitle: Strings.Preview.collapseAll, action: #selector(CopyingOutlineView.collapseAllClicked(_:)), keyEquivalent: "")
        return menu
    }

    /// The parent gives each parse its own view identity, so there is nothing to update.
    func updateNSView(_ scrollView: NSScrollView, context: Context) {}

    final class Coordinator: NSObject, NSOutlineViewDataSource, NSOutlineViewDelegate {
        var root: JSONNode?
        let font: NSFont

        init(fontSize: CGFloat) {
            font = .monospacedSystemFont(ofSize: fontSize, weight: .regular)
        }

        func show(_ value: JSONValue, in outline: NSOutlineView) {
            root = JSONNode(key: nil, value: value)
            outline.reloadData()
            // A top-level array opens its first item, to show the shape of the data.
            if case .array = value, let first = topLevel.first, first.isContainer { outline.expandItem(first) }
        }

        /// The root's members are the first level; a lone value (`42`) is its own row.
        private var topLevel: [JSONNode] {
            guard let root else { return [] }
            return root.isContainer ? root.children : [root]
        }

        func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
            guard let node = item as? JSONNode else { return topLevel.count }
            return node.children.count
        }

        func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
            guard let node = item as? JSONNode else { return topLevel[index] }
            return node.children[index]
        }

        func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
            (item as? JSONNode)?.isContainer ?? false
        }

        func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
            guard let node = item as? JSONNode else { return nil }
            let identifier = NSUserInterfaceItemIdentifier("row")
            let cell = outlineView.makeView(withIdentifier: identifier, owner: nil) as? NSTableCellView ?? Self.makeCell(identifier)
            cell.textField?.attributedStringValue = label(for: node, isExpanded: outlineView.isItemExpanded(node))
            // Long strings are cut to one line; the full value shows on hover.
            if case .string(let raw) = node.value, raw.utf8.count > 40 {
                cell.toolTip = String(JSONValue.unescape(raw).prefix(2000))
            } else {
                cell.toolTip = nil
            }
            return cell
        }

        func outlineViewItemDidExpand(_ notification: Notification) { refresh(notification) }
        func outlineViewItemDidCollapse(_ notification: Notification) { refresh(notification) }

        /// A collapsed container shows a summary of its contents; an open one doesn't need it.
        private func refresh(_ notification: Notification) {
            guard let outline = notification.object as? NSOutlineView,
                  let node = notification.userInfo?["NSObject"] as? JSONNode else { return }
            let row = outline.row(forItem: node)
            if row >= 0 { outline.reloadData(forRowIndexes: [row], columnIndexes: [0]) }
        }

        private static func makeCell(_ identifier: NSUserInterfaceItemIdentifier) -> NSTableCellView {
            let cell = NSTableCellView()
            cell.identifier = identifier
            let field = NSTextField(labelWithString: "")
            field.lineBreakMode = .byTruncatingTail
            field.maximumNumberOfLines = 1
            field.cell?.usesSingleLineMode = true
            field.cell?.truncatesLastVisibleLine = true
            // Let the column's width win, so long values truncate instead of overflowing.
            field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            field.translatesAutoresizingMaskIntoConstraints = false
            field.allowsDefaultTighteningForTruncation = false
            cell.addSubview(field)
            cell.textField = field
            NSLayoutConstraint.activate([
                field.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
                field.trailingAnchor.constraint(lessThanOrEqualTo: cell.trailingAnchor, constant: -4),
                field.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            ])
            return cell
        }

        /// One line, cut at the end: an attributed string's own paragraph style would wrap it.
        private static let singleLine: NSParagraphStyle = {
            let style = NSMutableParagraphStyle()
            style.lineBreakMode = .byTruncatingTail
            return style
        }()

        func label(for node: JSONNode, isExpanded: Bool) -> NSAttributedString {
            let text = NSMutableAttributedString()
            let font = font
            func add(_ string: String, _ color: NSColor) {
                text.append(NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: Self.singleLine]))
            }
            if let key = node.key {
                add(key, node.isIndex ? .secondaryLabelColor : Theme.Syntax.key.color)
                add(": ", .secondaryLabelColor)
            }
            switch node.value {
            case .object(let members):
                add(isExpanded ? "{" : members.isEmpty ? "{}" : "{ \(Self.summary(members.count, open: "{")) }", .secondaryLabelColor)
            case .array(let items):
                add(isExpanded ? "[" : items.isEmpty ? "[]" : "[ \(Self.summary(items.count, open: "[")) ]", .secondaryLabelColor)
            case .string(let raw):
                // Only the start of a long string fits on the row anyway.
                let shown = JSONValue.unescape(String(raw.prefix(1000))).replacingOccurrences(of: "\n", with: "⏎")
                add("\"\(shown)\"", Theme.Syntax.string.color)
            case .number(let raw): add(raw, Theme.Syntax.number.color)
            case .bool(let value): add(value ? "true" : "false", Theme.Syntax.keyword.color)
            case .null: add("null", Theme.Syntax.keyword.color)
            }
            return text
        }

        private static func summary(_ count: Int, open: String) -> String {
            open == "{" ? Strings.Preview.keyCount(count) : Strings.Preview.itemCount(count)
        }
    }
}

/// Copies the selected value as JSON with ⌘C, and backs the context menu.
final class CopyingOutlineView: NSOutlineView {
    /// AppKit places the chevron for a 13 pt row, so it sinks below larger text. Center it in the row.
    override func frameOfOutlineCell(atRow row: Int) -> NSRect {
        var frame = super.frameOfOutlineCell(atRow: row)
        guard !frame.isEmpty else { return frame }
        frame.origin.y = rect(ofRow: row).midY - frame.height / 2
        return frame
    }

    @objc func copy(_ sender: Any?) {
        copyValue(atRow: selectedRow)
    }

    @objc func copyClicked(_ sender: Any?) { copyValue(atRow: clickedRow) }

    @objc func expandAllClicked(_ sender: Any?) {
        if clickedRow >= 0 { expandItem(item(atRow: clickedRow), expandChildren: true) }
    }

    @objc func collapseAllClicked(_ sender: Any?) {
        if clickedRow >= 0 { collapseItem(item(atRow: clickedRow), collapseChildren: true) }
    }

    private func copyValue(atRow row: Int) {
        guard let node = item(atRow: row) as? JSONNode else { return }
        let text: String
        if case .string(let raw) = node.value {
            text = JSONValue.unescape(raw)
        } else {
            text = JSON.string(from: node.value)
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(copy(_:)) { return selectedRow >= 0 }
        if item.action == #selector(expandAllClicked(_:)) || item.action == #selector(collapseAllClicked(_:)) {
            return (self.item(atRow: clickedRow) as? JSONNode)?.isContainer == true
        }
        if item.action == #selector(copyClicked(_:)) { return clickedRow >= 0 }
        return super.validateUserInterfaceItem(item)
    }
}
