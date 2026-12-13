import FindFeature
import PaletteFeature
import SwiftUI
import SlateResources

/// The main window. Tabs live in the sidebar; hiding the sidebar moves them to a strip on top.
public struct WorkspaceView: View {
    @Bindable var workspace: Workspace
    @State private var columnVisibility: NavigationSplitViewVisibility

    public init(workspace: Workspace) {
        self.workspace = workspace
        _columnVisibility = State(initialValue: workspace.settings.tabsOnTop ? .detailOnly : .all)
    }

    public var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView(workspace: workspace)
                .navigationSplitViewColumnWidth(min: 200, ideal: 250, max: 380)
        } detail: {
            EditorArea(workspace: workspace)
                .toolbar { toolbar }
        }
        .navigationTitle(workspace.selected?.displayName ?? AppInfo.name)
        .navigationSubtitle(subtitle)
        .overlay(alignment: .top) { palette }
        .onChange(of: columnVisibility) {
            let onTop = columnVisibility == .detailOnly
            if workspace.settings.tabsOnTop != onTop { workspace.settings.tabsOnTop = onTop }
        }
        .onChange(of: workspace.settings.tabsOnTop) {
            withAnimation(.snappy) { columnVisibility = workspace.settings.tabsOnTop ? .detailOnly : .all }
        }
    }

    private var subtitle: String {
        guard let document = workspace.selected else { return "" }
        if document.fileURL == nil { return Strings.Tabs.unsaved }
        return document.isDirty ? Strings.Tabs.locationEdited(document.locationDescription) : document.locationDescription
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button { workspace.showFind(replace: false) } label: { Label(Strings.Find.title, systemImage: "magnifyingglass") }
                .help(Strings.Command.withShortcut(Strings.Find.title, Shortcuts.find.display))
                .disabled(workspace.selected == nil)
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

/// Editor plus everything floating over it, and the status bar below.
struct EditorArea: View {
    @Bindable var workspace: Workspace

    var body: some View {
        VStack(spacing: 0) {
            if workspace.settings.tabsOnTop {
                TabStrip(workspace: workspace)
            }
            ZStack(alignment: .topTrailing) {
                if let document = workspace.selected {
                    EditorHost(workspace: workspace, document: document)
                        .overlay {
                            if document.isLoading {
                                ProgressView().controlSize(.large)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .background(Theme.editorBackgroundColor)
                            }
                        }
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
                } else {
                    EmptyWorkspaceView(workspace: workspace)
                }
            }
            if let document = workspace.selected {
                StatusBar(workspace: workspace, document: document, editor: workspace.editor(for: document))
            }
        }
        .background(Theme.editorBackgroundColor)
    }
}

struct EmptyWorkspaceView: View {
    let workspace: Workspace

    var body: some View {
        ContentUnavailableView {
            Label(Strings.Tabs.emptyTitle, systemImage: "doc.text")
        } description: {
            Text(Strings.Tabs.emptyMessage)
        } actions: {
            Button(Strings.Command.newTab) { workspace.newTab() }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
            Button(Strings.Command.open) { workspace.showOpenPanel() }
                .buttonStyle(.glass)
            if workspace.canReopenClosedTab {
                Button(Strings.Command.reopenClosedTab) { workspace.showClosedTabs() }
                    .buttonStyle(.link)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
