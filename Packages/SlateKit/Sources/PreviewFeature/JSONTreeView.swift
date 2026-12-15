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
        outline.textFont = .monospacedSystemFont(ofSize: fontSize, weight: .regular)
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
            let cell = outlineView.makeView(withIdentifier: identifier, owner: nil) as? NSTableCellView ?? Self.makeCell(identifier, font: font)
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

        private static func makeCell(_ identifier: NSUserInterfaceItemIdentifier, font: NSFont) -> NSTableCellView {
            let cell = NSTableCellView()
            cell.identifier = identifier
            let field = NSTextField(labelWithString: "")
            // The field sizes and places its text by its own font, so it must match the text's.
            field.font = font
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
    /// The rows' font. The chevrons are sized and placed from it, so they line up at any size.
    var textFont: NSFont = .monospacedSystemFont(ofSize: 13, weight: .regular) {
        didSet { textMetrics = Self.metrics(for: textFont) }
    }
    private lazy var textMetrics = Self.metrics(for: textFont)

    /// AppKit's chevron has a fixed size and sits low in its button, so it drifts away from larger
    /// or smaller text. Use a button that draws its own chevron, sized from the font.
    override func makeView(withIdentifier identifier: NSUserInterfaceItemIdentifier, owner: Any?) -> NSView? {
        let view = super.makeView(withIdentifier: identifier, owner: owner)
        guard identifier == NSOutlineView.disclosureButtonIdentifier, let button = view as? NSButton else { return view }
        if let chevron = button as? ChevronButton {
            chevron.size = textFont.pointSize
            return chevron
        }
        let chevron = ChevronButton(size: textFont.pointSize)
        chevron.identifier = identifier
        chevron.target = button.target
        chevron.action = button.action
        return chevron
    }

    /// Centers the chevron on the middle of the letters rather than on the row, whose text box
    /// also holds room for descenders.
    override func frameOfOutlineCell(atRow row: Int) -> NSRect {
        var frame = super.frameOfOutlineCell(atRow: row)
        guard !frame.isEmpty else { return frame }
        let rowRect = rect(ofRow: row)
        let fieldTop = rowRect.midY - textMetrics.height / 2
        let middle = fieldTop + textMetrics.baseline - (textFont.capHeight + textFont.xHeight) / 4
        frame.size.height = rowRect.height
        frame.origin.y = middle - frame.height / 2
        // Wide enough for the turned-down chevron, around the same center.
        let width = max(frame.width, ChevronButton.extent(for: textFont.pointSize) + 2)
        frame.origin.x = frame.midX - width / 2
        frame.size.width = width
        return frame
    }

    /// Where a one-line label in this font puts its baseline, and how tall it is.
    private static func metrics(for font: NSFont) -> (height: CGFloat, baseline: CGFloat) {
        let field = NSTextField(labelWithString: "x")
        field.font = font
        field.sizeToFit()
        return (field.intrinsicContentSize.height, field.firstBaselineOffsetFromTop)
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

/// A disclosure button that draws its chevron in the middle of its bounds: pointing right when
/// closed, down when open.
final class ChevronButton: NSButton {
    var size: CGFloat { didSet { needsDisplay = true } }

    init(size: CGFloat) {
        self.size = size
        super.init(frame: .zero)
        setButtonType(.toggle)
        isBordered = false
        title = ""
        imagePosition = .noImage
        focusRingType = .none
        setAccessibilityRole(.disclosureTriangle)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var state: NSControl.StateValue { didSet { needsDisplay = true } }

    /// The chevron's longer side at this font size.
    static func extent(for size: CGFloat) -> CGFloat { (size * 0.5).rounded() }

    override func draw(_ dirtyRect: NSRect) {
        let long = Self.extent(for: size)
        let short = long / 2
        let center = NSPoint(x: bounds.midX, y: bounds.midY)
        // Points are written with y growing downward; unflip them for an unflipped view.
        func point(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
            NSPoint(x: center.x + x, y: isFlipped ? center.y + y : center.y - y)
        }
        let path = NSBezierPath()
        if state == .on {
            path.move(to: point(-short, -short / 2))
            path.line(to: point(0, short / 2))
            path.line(to: point(short, -short / 2))
        } else {
            path.move(to: point(-short / 2, -short))
            path.line(to: point(short / 2, 0))
            path.line(to: point(-short / 2, short))
        }
        path.lineWidth = max(1.5, size * 0.1)
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        NSColor.secondaryLabelColor.setStroke()
        path.stroke()
    }
}
