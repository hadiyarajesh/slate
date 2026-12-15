import AppKit
import SessionStore
import FindFeature
import PaletteFeature
import PreviewFeature
import SwiftUI
import SlateResources

/// The main window. Tabs live in the sidebar; hiding the sidebar moves them to a strip on top.
/// With no tabs open the sidebar stays hidden, so the start page has the window to itself.
public struct WorkspaceView: View {
    @Bindable var workspace: Workspace
    @State private var columnVisibility: NavigationSplitViewVisibility

    public init(workspace: Workspace) {
        self.workspace = workspace
        _columnVisibility = State(initialValue: Self.visibility(for: workspace))
    }

    private static func visibility(for workspace: Workspace) -> NavigationSplitViewVisibility {
        workspace.settings.tabsOnTop || workspace.documents.isEmpty ? .detailOnly : .all
    }

    public var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView(workspace: workspace)
                .navigationSplitViewColumnWidth(min: 200, ideal: 250, max: 380)
                .toolbar(removing: workspace.documents.isEmpty ? .sidebarToggle : nil)
        } detail: {
            EditorArea(workspace: workspace)
                .toolbar { toolbar }
        }
        .navigationTitle(workspace.selected?.displayName ?? AppInfo.name)
        .navigationSubtitle(subtitle)
        .overlay(alignment: .top) { palette }
        // Files dropped anywhere outside the text (the sidebar, the tab bar, the start page) open
        // as tabs; the text view handles drops on itself.
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            guard !files.isEmpty else { return false }
            workspace.open(files)
            return true
        }
        .onChange(of: columnVisibility) {
            // Hiding the sidebar for the start page isn't a choice of tab position.
            guard !workspace.documents.isEmpty else { return }
            let onTop = columnVisibility == .detailOnly
            if workspace.settings.tabsOnTop != onTop { workspace.settings.tabsOnTop = onTop }
        }
        .onChange(of: workspace.settings.tabsOnTop) {
            withAnimation(.snappy) { columnVisibility = Self.visibility(for: workspace) }
        }
        .onChange(of: workspace.documents.isEmpty) {
            withAnimation(.snappy) { columnVisibility = Self.visibility(for: workspace) }
        }
    }

    private var subtitle: String {
        guard let document = workspace.selected else { return "" }
        if document.fileURL == nil { return Strings.Tabs.unsaved }
        return document.isDirty ? Strings.Tabs.locationEdited(document.locationDescription) : document.locationDescription
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if let document = workspace.selected, document.previewKind != nil {
            ToolbarItem(placement: .primaryAction) {
                Picker(Strings.Preview.mode, selection: Binding(
                    get: { document.isPreviewing },
                    set: { if $0 != document.isPreviewing { workspace.togglePreview(document) } }
                )) {
                    Text(Strings.Preview.raw).tag(false)
                    Text(Strings.Preview.preview).tag(true)
                }
                .pickerStyle(.segmented)
                .help(Strings.Command.withShortcut(Strings.Command.showPreview, Shortcuts.togglePreview.display))
            }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button { workspace.showFind(replace: false) } label: { Label(Strings.Find.title, systemImage: "magnifyingglass") }
                .help(Strings.Command.withShortcut(Strings.Find.title, Shortcuts.find.display))
                .disabled(workspace.selected == nil)
            Menu { TextToolsMenu(workspace: workspace) } label: {
                Label(Strings.TextTools.section, systemImage: "wrench.adjustable")
            }
            .menuIndicator(.hidden)
            .help(Strings.TextTools.section)
            .disabled(!workspace.canUseTextTools)
            Button { workspace.showPalette(.commands) } label: { Label(Strings.Command.commandPaletteTitle, systemImage: "command") }
                .help(Strings.Command.withShortcut(Strings.Command.commandPaletteTitle, Shortcuts.commandPalette.display))
            Button { workspace.newTab() } label: { Label(Strings.Command.newTab, systemImage: "plus") }
                .help(Strings.Command.withShortcut(Strings.Command.newTab, Shortcuts.newTab.display))
        }
    }

    private func placeholder(for mode: PaletteRequest.Mode) -> String {
        switch mode {
        case .commands: Strings.Palette.commandsPlaceholder
        case .tabs: Strings.Palette.tabsPlaceholder
        case .closedTabs: Strings.Palette.closedTabsPlaceholder
        case .findInTabs: Strings.Find.findInTabsPlaceholder
        case .line:
            Strings.Palette.linePlaceholder((workspace.selected?.editor?.lineIndex.lineCount ?? 1).formatted())
        }
    }

    @ViewBuilder
    private var palette: some View {
        if let request = workspace.palette {
            ZStack(alignment: .top) {
                Theme.paletteScrim
                    .contentShape(.rect)
                    .onTapGesture { workspace.dismissPalette() }
                PaletteView(
                    placeholder: placeholder(for: request.mode),
                    initialQuery: request.initialQuery,
                    items: { query in workspace.paletteItems(mode: request.mode, query: query) },
                    onDismiss: { workspace.dismissPalette() }
                )
                .padding(.top, 70)
                .id(request.token)
            }
            .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
        }
    }
}

/// The editor (or two, when split) with everything floating over it, and the status bar below.
struct EditorArea: View {
    @Bindable var workspace: Workspace

    var body: some View {
        VStack(spacing: 0) {
            if workspace.settings.tabsOnTop && !workspace.documents.isEmpty {
                TabStrip(workspace: workspace)
            }
            if workspace.selected == nil {
                EmptyWorkspaceView(workspace: workspace)
            } else {
                // One structure with or without a split, so the left pane keeps its views. AppKit
                // views can't be shared: a replaced pane that updates late would take its editor back.
                SplitPanes(isSplit: workspace.isSplit) {
                    PaneView(workspace: workspace, pane: .left)
                } right: {
                    PaneView(workspace: workspace, pane: .right)
                }
            }
            if let document = workspace.selected, let editor = workspace.selectedEditor {
                StatusBar(workspace: workspace, document: document, editor: editor)
            }
        }
        .background(Theme.editorBackgroundColor(workspace.settings.themes))
    }
}

/// Two panes with a draggable divider. The left pane stays the same view with or without the
/// right one; the split opens at half and half, and double-clicking the divider evens it out again.
struct SplitPanes<Left: View, Right: View>: View {
    let isSplit: Bool
    @ViewBuilder let left: Left
    @ViewBuilder let right: Right
    @State private var fraction: CGFloat = 0.5
    @State private var dragStart: CGFloat?
    private let minimumWidth: CGFloat = 220
    private let dividerWidth: CGFloat = 1

    var body: some View {
        GeometryReader { proxy in
            let total = proxy.size.width
            let leftWidth = isSplit ? clampedLeftWidth(total: total) : total
            HStack(spacing: 0) {
                left.frame(width: leftWidth)
                if isSplit {
                    divider(total: total)
                    right.frame(maxWidth: .infinity)
                }
            }
        }
        .onChange(of: isSplit) { if isSplit { fraction = 0.5 } }
    }

    private func clampedLeftWidth(total: CGFloat) -> CGFloat {
        let available = total - dividerWidth
        guard available > minimumWidth * 2 else { return max(0, available / 2) }
        return min(max(available * fraction, minimumWidth), available - minimumWidth)
    }

    private func divider(total: CGFloat) -> some View {
        Rectangle()
            .fill(Theme.tabDivider)
            .frame(width: dividerWidth)
            .frame(maxHeight: .infinity)
            .overlay {
                // A wider, invisible grab area centred on the line.
                Color.clear
                    .frame(width: 9)
                    .contentShape(.rect)
                    .onHover { inside in
                        if inside { NSCursor.columnResize.push() } else { NSCursor.pop() }
                    }
                    .gesture(
                        DragGesture(minimumDistance: 1, coordinateSpace: .global)
                            .onChanged { value in
                                let available = max(1, total - dividerWidth)
                                let start = dragStart ?? fraction
                                if dragStart == nil { dragStart = start }
                                fraction = start + value.translation.width / available
                            }
                            .onEnded { _ in
                                dragStart = nil
                                let available = max(1, total - dividerWidth)
                                fraction = clampedLeftWidth(total: total) / available
                            }
                    )
                    .onTapGesture(count: 2) { fraction = 0.5 }
            }
            .zIndex(1)
    }
}

/// One side of the editor area: the tab's text or preview, with find and banners in the
/// focused pane, and a small header naming the tab when the window is split.
struct PaneView: View {
    @Bindable var workspace: Workspace
    let pane: Pane

    var body: some View {
        if let document = workspace.document(in: pane), let editor = workspace.editor(in: pane) {
            let isFocused = workspace.focusedPane == pane
            VStack(spacing: 0) {
                if workspace.isSplit {
                    PaneHeader(workspace: workspace, document: document, pane: pane, isFocused: isFocused)
                }
                ZStack(alignment: .topTrailing) {
                    if let kind = document.previewKind, document.isPreviewing {
                        PreviewView(kind: kind, revision: document.previewRevision,
                                    fontSize: workspace.settings.editor.fontSize,
                                    text: { [editor] in editor.text },
                                    showProblem: { [workspace] offset in workspace.showInText(document, at: offset) })
                            .id(document.id)
                            .simultaneousGesture(TapGesture().onEnded { workspace.focus(pane) })
                    } else {
                        EditorHost(editor: editor, isFocused: isFocused)
                            .overlay {
                                if document.isLoading {
                                    ProgressView().controlSize(.large)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                                        .background(Theme.editorBackgroundColor(workspace.settings.themes))
                                }
                            }
                    }
                    if isFocused {
                        VStack(alignment: .trailing, spacing: 8) {
                            if document.changedOnDisk {
                                DiskChangeBanner(workspace: workspace, document: document)
                            }
                            if workspace.find.isVisible {
                                FindBar(model: workspace.find)
                            }
                        }
                        .padding(.top, 8)
                        .padding(.horizontal, 14)
                        .animation(.snappy(duration: 0.2), value: workspace.find.isVisible)
                    }
                }
            }
            .frame(minWidth: 220)
        }
    }
}

/// Names the tab in each pane of a split; the right pane's header can close the split.
struct PaneHeader: View {
    let workspace: Workspace
    let document: Document
    let pane: Pane
    let isFocused: Bool
    @State private var isHoveringClose = false

    var body: some View {
        HStack(spacing: 6) {
            if document.isDirty {
                Circle().fill(Theme.unsavedDot).frame(width: 6, height: 6)
            }
            Text(document.displayName)
                .font(.system(size: 12, weight: isFocused ? .semibold : .regular))
                .foregroundStyle(isFocused ? .primary : .secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 8)
            if pane == .right {
                Button { workspace.closeSplit() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 18)
                        .background(isHoveringClose ? Theme.tabCloseHoverFill : .clear, in: .rect(cornerRadius: 5))
                }
                .buttonStyle(.plain)
                .onHover { isHoveringClose = $0 }
                .help(Strings.Command.withShortcut(Strings.Command.closeSplit, Shortcuts.toggleSplit.display))
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 28)
        .background(isFocused ? Theme.paneHeaderFocusedFill : Theme.paneHeaderFill)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.tabDivider).frame(height: 1) }
        .contentShape(.rect)
        .onTapGesture { workspace.focus(pane) }
    }
}

/// Start page shown when no tabs are open: the app, the main actions with their shortcuts, and
/// recently opened files.
struct EmptyWorkspaceView: View {
    let workspace: Workspace

    private var recentFiles: [RecentFile] { Array(workspace.recentFiles.prefix(5)) }

    var body: some View {
        // Centered by a minimum height rather than a center scroll anchor: the anchor nudges the
        // scroll position on every frame of a size change, and each nudge past the top makes the
        // toolbar draw its scrolled background.
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 28) {
                    VStack(spacing: 10) {
                        Image(nsImage: NSApp.applicationIconImage)
                            .resizable()
                            .frame(width: 88, height: 88)
                        Text(AppInfo.name)
                            .font(.system(size: 26, weight: .semibold))
                        Text(Strings.Tabs.emptyMessage)
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }

                    StartSection {
                        StartRow(systemImage: "square.and.pencil", title: Strings.Command.newTab,
                                 shortcut: Shortcuts.newTab.display) { workspace.newTab() }
                        StartRow(systemImage: "folder", title: Strings.Command.open,
                                 shortcut: Shortcuts.open.display) { workspace.showOpenPanel() }
                        if workspace.canReopenClosedTab {
                            StartRow(systemImage: "arrow.uturn.backward", title: Strings.Command.reopenClosedTab,
                                     shortcut: Shortcuts.reopenClosedTab.display) { workspace.showClosedTabs() }
                        }
                    }

                    if !recentFiles.isEmpty {
                        StartSection(title: Strings.Tabs.recentFiles) {
                            ForEach(recentFiles, id: \.path) { recent in
                                let url = URL(fileURLWithPath: recent.path)
                                StartRow(fileIcon: url, title: url.lastPathComponent,
                                         detail: Document.abbreviate(url.deletingLastPathComponent().path),
                                         onRemove: { withAnimation(.snappy) { workspace.removeRecent(recent) } }) {
                                    workspace.openRecent(recent)
                                }
                            }
                        }
                    }
                }
                .frame(width: 380)
                .padding(.vertical, 48)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

private struct StartSection<Content: View>: View {
    var title: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 12)
            }
            VStack(spacing: 2) { content }
                .padding(6)
                .background(Theme.startCardFill, in: .rect(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.startCardStroke))
        }
    }
}

private struct StartRow: View {
    private enum Icon { case symbol(String), file(URL) }

    private let icon: Icon
    private let title: String
    private let detail: String?
    private let shortcut: String?
    private let onRemove: (() -> Void)?
    private let action: () -> Void
    @State private var isHovering = false
    @State private var isHoveringRemove = false

    init(systemImage: String, title: String, shortcut: String, action: @escaping () -> Void) {
        icon = .symbol(systemImage)
        self.title = title
        detail = nil
        self.shortcut = shortcut
        onRemove = nil
        self.action = action
    }

    init(fileIcon url: URL, title: String, detail: String, onRemove: @escaping () -> Void, action: @escaping () -> Void) {
        icon = .file(url)
        self.title = title
        self.detail = detail
        shortcut = nil
        self.onRemove = onRemove
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                iconView.frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 13.5))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let detail {
                        Text(detail)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.head)
                    }
                }
                Spacer(minLength: 12)
                if let shortcut {
                    Text(shortcut)
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.trailing, onRemove == nil ? 0 : 24)
            .frame(height: detail == nil ? 38 : 44)
            .background(isHovering ? Theme.startRowHoverFill : .clear, in: .rect(cornerRadius: 9))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // Beside the row's button rather than inside it: a button within a button doesn't get the click.
        .overlay(alignment: .trailing) {
            if let onRemove, isHovering {
                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .background(isHoveringRemove ? Theme.tabCloseHoverFill : .clear, in: .rect(cornerRadius: 5))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .onHover { isHoveringRemove = $0 }
                .help(Strings.Tabs.removeRecent)
                .padding(.trailing, 10)
            }
        }
        .onHover { isHovering = $0 }
    }

    @ViewBuilder
    private var iconView: some View {
        switch icon {
        case .symbol(let name):
            Image(systemName: name)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 28, height: 28)
                .background(Color.accentColor.opacity(0.14), in: .rect(cornerRadius: 7))
        case .file(let url):
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .frame(width: 26, height: 26)
        }
    }
}

struct DiskChangeBanner: View {
    let workspace: Workspace
    let document: Document

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.bannerIcon)
            Text(Strings.Banner.changedByAnotherApp(document.displayName))
                .lineLimit(2)
            Spacer(minLength: 12)
            Button(Strings.Banner.keepMyVersion) { workspace.keepEdits(document) }
            Button(Strings.Banner.reload) { workspace.reloadFromDisk(document) }
                .buttonStyle(.borderedProminent)
        }
        .font(.callout)
        .padding(.vertical, 8)
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .frame(maxWidth: 620)
        .glassEffect(.regular.tint(Theme.bannerTint), in: .rect(cornerRadius: 14))
    }
}
