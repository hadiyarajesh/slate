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

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let outline = CopyingOutlineView()
        let column = NSTableColumn(identifier: .init("value"))
        column.resizingMask = .autoresizingMask
        outline.addTableColumn(column)
        outline.outlineTableColumn = column
        outline.headerView = nil
        outline.style = .plain
        outline.rowSizeStyle = .custom
        outline.rowHeight = 22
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
        scrollView.contentInsets = NSEdgeInsets(top: 10, left: 8, bottom: 10, right: 8)
        context.coordinator.show(root, in: outline)
        return scrollView
    }

    /// The parent gives each parse its own view identity, so there is nothing to update.
    func updateNSView(_ scrollView: NSScrollView, context: Context) {}

    final class Coordinator: NSObject, NSOutlineViewDataSource, NSOutlineViewDelegate {
        var root: JSONNode?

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
            cell.textField?.attributedStringValue = Self.label(for: node, isExpanded: outlineView.isItemExpanded(node))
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

        private static let font = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular)

        static func label(for node: JSONNode, isExpanded: Bool) -> NSAttributedString {
            let text = NSMutableAttributedString()
            func add(_ string: String, _ color: NSColor) {
                text.append(NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color]))
            }
            if let key = node.key {
                add(key, node.isIndex ? .secondaryLabelColor : Theme.Syntax.key.color)
                add(": ", .secondaryLabelColor)
            }
            switch node.value {
            case .object(let members):
                add(isExpanded ? "{" : members.isEmpty ? "{}" : "{ \(summary(members.count, open: "{")) }", .secondaryLabelColor)
            case .array(let items):
                add(isExpanded ? "[" : items.isEmpty ? "[]" : "[ \(summary(items.count, open: "[")) ]", .secondaryLabelColor)
            case .string(let raw):
                add("\"\(JSONValue.unescape(raw).replacingOccurrences(of: "\n", with: "⏎"))\"", Theme.Syntax.string.color)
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

/// Copies the selected value as JSON with ⌘C.
final class CopyingOutlineView: NSOutlineView {
    @objc func copy(_ sender: Any?) {
        guard let node = item(atRow: selectedRow) as? JSONNode else { return }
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
        return super.validateUserInterfaceItem(item)
    }
}
