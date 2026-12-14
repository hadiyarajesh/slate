import SwiftUI
import SlateResources

/// Vertical tabs. Drag to reorder; the × appears on hover.
struct SidebarView: View {
    @Bindable var workspace: Workspace

    var body: some View {
        // Plain rows rather than a List: a List takes keyboard focus on double-click and turns the
        // selection accent blue, while typing should always stay in the editor.
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(Strings.Tabs.openTabs)
                    Spacer()
                    Text("\(workspace.documents.count)").monospacedDigit()
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 10)
                .padding(.bottom, 4)

                ForEach(workspace.documents) { document in
                    if !document.isPinned, workspace.pinnedCount > 0, document.id == workspace.documents[workspace.pinnedCount].id {
                        Rectangle().fill(Theme.tabDivider).frame(height: 1)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                    }
                    SidebarRow(workspace: workspace, document: document, isSelected: document.id == workspace.selectedID)
                        .onTapGesture { workspace.select(document) }
                        .contextMenu { TabContextMenu(workspace: workspace, document: document) }
                        .draggable(document.id.uuidString)
                        .dropDestination(for: String.self) { items, _ in
                            guard let id = items.first.flatMap(UUID.init(uuidString:)) else { return false }
                            withAnimation(.snappy) { workspace.moveDocument(id, before: document.id) }
                            return true
                        }
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 6)
            // Dropping below the last tab moves the dragged tab to the end.
            Color.clear.frame(height: 80)
                .dropDestination(for: String.self) { items, _ in
                    guard let id = items.first.flatMap(UUID.init(uuidString:)) else { return false }
                    withAnimation(.snappy) { workspace.moveDocument(id, before: nil) }
                    return true
                }
        }
        .scrollIndicators(.automatic)
        .safeAreaInset(edge: .bottom) {
            Button { workspace.newTab() } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus")
                    Text(Strings.Command.newTab)
                    Spacer()
                    Text(Shortcuts.newTab.display).foregroundStyle(.tertiary)
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .frame(height: 32)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 8)
            .padding(.bottom, 8)
        }
    }
}

private struct SidebarRow: View {
    let workspace: Workspace
    let document: Document
    let isSelected: Bool
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 10) {
            Text(document.badge)
                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                .foregroundStyle(Theme.sidebarBadgeText(isSavedFile: document.fileURL != nil))
                .frame(width: 30, height: 22)
                .background(Theme.sidebarBadgeFill(isSavedFile: document.fileURL != nil), in: .rect(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 1) {
                Text(document.displayName)
                    .lineLimit(1)
                Text(document.locationDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 4)
            if isHovering, document.isPinned {
                // Pinned tabs offer to unpin rather than close; ⌘W and the menu still close them.
                Button { withAnimation(.snappy) { workspace.togglePin(document) } } label: {
                    Image(systemName: "pin.slash")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(width: 18, height: 18)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help(Strings.Command.unpinTab)
            } else if isHovering {
                Button { workspace.close(document) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .frame(width: 18, height: 18)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help(Strings.Command.closeTab)
            } else if document.isPinned && !document.showsUnsavedDot {
                Image(systemName: "pin.fill")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.tertiary)
                    .frame(width: 18)
            } else if document.showsUnsavedDot {
                Circle().fill(Theme.unsavedDot).frame(width: 7, height: 7)
                    .frame(width: 18)
                    .help(Strings.Tabs.unsavedChanges)
            }
        }
        .padding(.vertical, 7)
        .padding(.horizontal, 8)
        .background(
            isSelected ? Theme.sidebarSelectedFill : (isHovering ? Theme.sidebarHoverFill : Color.clear),
            in: .rect(cornerRadius: 10)
        )
        .contentShape(.rect)
        .onHover { isHovering = $0 }
    }
}

struct TabContextMenu: View {
    let workspace: Workspace
    let document: Document

    var body: some View {
        Button(document.isPinned ? Strings.Command.unpinTab : Strings.Command.pinTab) {
            withAnimation(.snappy) { workspace.togglePin(document) }
        }
        Divider()
        Button(Strings.Command.closeTab) { workspace.close(document) }
        Button(Strings.Command.closeOtherTabs) { workspace.closeOthers(document) }
            .disabled(workspace.documents.count < 2)
        Divider()
        Button(document.fileURL == nil ? Strings.Command.saveEllipsis : Strings.Command.save) { workspace.save(document) }
        if document.fileURL != nil {
            Button(Strings.Command.revealInFinder) { workspace.revealInFinder(document) }
            Button(Strings.Command.copyPath) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(document.fileURL?.path ?? "", forType: .string)
            }
        }
    }
}
