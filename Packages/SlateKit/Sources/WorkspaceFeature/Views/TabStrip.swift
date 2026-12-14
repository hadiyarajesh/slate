import SwiftUI
import SlateResources

/// Horizontal tabs, shown when the sidebar is hidden. Tabs share the bar's width like Safari's,
/// separated by thin dividers; the selected tab is a raised glass segment. With too many tabs to
/// fit, they keep a minimum width and the bar scrolls.
///
/// No GlassEffectContainer or glassEffectID: with glass morphing on, unselected tabs could stop
/// rendering until a hover redrew them.
struct TabStrip: View {
    @Bindable var workspace: Workspace
    @State private var hoveredID: Document.ID?
    @State private var availableWidth: CGFloat = 0

    private static let minTabWidth: CGFloat = 120
    private static let maxTabWidth: CGFloat = 280

    var body: some View {
        let fits = CGFloat(workspace.documents.count) * Self.minTabWidth <= availableWidth
        Group {
            if fits {
                tabs(fill: true)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal) { tabs(fill: false) }
                        .scrollIndicators(.never)
                        .onChange(of: workspace.selectedID) {
                            withAnimation(.snappy) { proxy.scrollTo(workspace.selectedID) }
                        }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { availableWidth = $0 }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Theme.tabBarBackground)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func tabs(fill: Bool) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(workspace.documents.enumerated()), id: \.element.id) { index, document in
                if index > 0 {
                    divider(between: workspace.documents[index - 1].id, and: document.id)
                }
                TabItem(workspace: workspace, document: document,
                        isSelected: document.id == workspace.selectedID,
                        isHovered: hoveredID == document.id)
                    .frame(minWidth: Self.minTabWidth, maxWidth: fill ? Self.maxTabWidth : Self.minTabWidth + 40)
                    .onHover { hovering in
                        if hovering { hoveredID = document.id } else if hoveredID == document.id { hoveredID = nil }
                    }
                    .id(document.id)
            }
        }
    }

    /// Hidden next to the selected or hovered tab, whose own background already separates it.
    private func divider(between left: Document.ID, and right: Document.ID) -> some View {
        let hidden = [left, right].contains { $0 == workspace.selectedID || $0 == hoveredID }
        return Rectangle()
            .fill(hidden ? Color.clear : Theme.tabDivider)
            .frame(width: 1, height: 16)
    }
}

private struct TabItem: View {
    let workspace: Workspace
    let document: Document
    let isSelected: Bool
    let isHovered: Bool

    var body: some View {
        ZStack {
            if document.isPinned {
                HStack {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 8.5))
                        .foregroundStyle(.tertiary)
                    Spacer()
                }
                .padding(.horizontal, 10)
            }
            Text(document.displayName)
                .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? .primary : .secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.horizontal, 26)
            HStack {
                Spacer()
                trailingSlot
            }
            .padding(.horizontal, 6)
        }
        .frame(height: 28)
        .frame(maxWidth: .infinity)
        .contentShape(.rect(cornerRadius: 8))
        .background {
            if !isSelected && isHovered {
                RoundedRectangle(cornerRadius: 8).fill(Theme.tabHoverFill)
            }
        }
        .modifier(SelectedGlass(isSelected: isSelected))
        .onTapGesture { workspace.select(document) }
        .contextMenu { TabContextMenu(workspace: workspace, document: document) }
        .draggable(document.id.uuidString)
        .dropDestination(for: String.self) { items, _ in
            guard let id = items.first.flatMap(UUID.init(uuidString:)) else { return false }
            withAnimation(.snappy) { workspace.moveDocument(id, before: document.id) }
            return true
        }
        .help(document.fileURL?.path ?? document.displayName)
    }

    /// Close button on hover and on the selected tab; otherwise the unsaved dot, if any. Both sit on
    /// the right, so the close button takes the dot's place.
    @ViewBuilder
    private var trailingSlot: some View {
        if isHovered || isSelected {
            Button { workspace.close(document) } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .frame(width: 18, height: 18)
                    .background(isHovered ? Theme.tabCloseHoverFill : Color.clear, in: .circle)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
        } else if document.showsUnsavedDot {
            Circle().fill(Theme.unsavedDot).frame(width: 6, height: 6).frame(width: 18)
        }
    }
}

private struct SelectedGlass: ViewModifier {
    let isSelected: Bool

    func body(content: Content) -> some View {
        if isSelected {
            content.glassEffect(.regular.interactive(), in: .rect(cornerRadius: 8))
        } else {
            content
        }
    }
}
