import AppKit
import SessionStore
import FindFeature
import PaletteFeature
import PreviewFeature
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

/// Editor plus everything floating over it, and the status bar below.
struct EditorArea: View {
    @Bindable var workspace: Workspace

    var body: some View {
        VStack(spacing: 0) {
            if workspace.settings.tabsOnTop && !workspace.documents.isEmpty {
                TabStrip(workspace: workspace)
            }
            ZStack(alignment: .topTrailing) {
                if let document = workspace.selected, let kind = document.previewKind, document.isPreviewing {
                    PreviewView(kind: kind, revision: document.previewRevision,
                                text: { [workspace] in workspace.editor(for: document).text },
                                showProblem: { [workspace] offset in workspace.showInText(document, at: offset) })
                        .id(document.id)
                } else if let document = workspace.selected {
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

/// Start page shown when no tabs are open: the app, the main actions with their shortcuts, and
/// recently opened files.
struct EmptyWorkspaceView: View {
    let workspace: Workspace

    private var recentFiles: [RecentFile] { Array(workspace.recentFiles.prefix(5)) }

    var body: some View {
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
                                     detail: Document.abbreviate(url.deletingLastPathComponent().path)) {
                                workspace.openRecent(recent)
                            }
                        }
                    }
                }
            }
            .frame(width: 380)
            .padding(.vertical, 48)
            .frame(maxWidth: .infinity, minHeight: 0)
        }
        .scrollBounceBehavior(.basedOnSize)
        .defaultScrollAnchor(.center)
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
    private let action: () -> Void
    @State private var isHovering = false

    init(systemImage: String, title: String, shortcut: String, action: @escaping () -> Void) {
        icon = .symbol(systemImage)
        self.title = title
        detail = nil
        self.shortcut = shortcut
        self.action = action
    }

    init(fileIcon url: URL, title: String, detail: String, action: @escaping () -> Void) {
        icon = .file(url)
        self.title = title
        self.detail = detail
        shortcut = nil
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
            .frame(height: detail == nil ? 38 : 44)
            .background(isHovering ? Theme.startRowHoverFill : .clear, in: .rect(cornerRadius: 9))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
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
