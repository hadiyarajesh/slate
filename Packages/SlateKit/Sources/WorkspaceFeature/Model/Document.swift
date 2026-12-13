import AppKit
import EditorKit
import Observation
import SessionStore
import SlateCore
import SlateResources

/// One tab. Before its editor exists (e.g. a restored tab not yet shown) the text lives in
/// `pendingText`; afterwards the editor's text storage is the only copy.
@Observable
public final class Document: Identifiable {
    public let id: UUID
    public internal(set) var fileURL: URL?
    public internal(set) var isDirty = false
    public internal(set) var encoding: TextEncoding = .utf8
    public internal(set) var lineEnding: LineEnding = .lf
    public internal(set) var indentation: Indentation = .default
    public internal(set) var untitledTitle = Strings.Tabs.untitled
    public internal(set) var isLoading = false
    public internal(set) var changedOnDisk = false

    @ObservationIgnored var bookmark: Data?
    @ObservationIgnored var fileModificationDate: Date?
    @ObservationIgnored var isAccessingSecurityScope = false
    @ObservationIgnored var editor: EditorController?
    @ObservationIgnored var pendingText: String?
    @ObservationIgnored var pendingLineIndex: LineIndex?
    @ObservationIgnored var pendingSelection = NSRange(location: 0, length: 0)

    init(id: UUID = UUID()) {
        self.id = id
    }

    public var displayName: String { fileURL?.lastPathComponent ?? untitledTitle }

    public var kindName: String { FileKind.displayName(for: fileURL) }

    /// Short badge text for the tab list, e.g. "MD", "JSON".
    public var badge: String {
        guard let ext = fileURL?.pathExtension, !ext.isEmpty else { return "TXT" }
        return String(ext.uppercased().prefix(4))
    }

    /// "~/Projects/api" for files, "Unsaved" for untitled tabs.
    public var locationDescription: String {
        guard let fileURL else { return Strings.Tabs.unsaved }
        return Self.abbreviate(fileURL.deletingLastPathComponent().path)
    }

    var currentText: String { editor?.text ?? pendingText ?? "" }

    var selection: NSRange { editor?.selection ?? pendingSelection }

    /// A brand-new, empty untitled tab that opening a file may reuse.
    var isBlankUntitled: Bool { fileURL == nil && !isLoading && currentText.isEmpty }

    /// The dot means "differs from the file on disk". Untitled tabs have no file and are already
    /// kept by Slate, so a dot there would never go away and says nothing.
    public var showsUnsavedDot: Bool { isDirty && fileURL != nil }

    /// Unsaved content lives in a buffer file in app storage.
    var needsBuffer: Bool { fileURL == nil || isDirty }

    func refreshUntitledTitle() {
        guard fileURL == nil else { return }
        let text = currentText as NSString
        untitledTitle = UntitledTitle.make(from: text.substring(to: min(text.length, 2000)))
    }

    func record() -> TabRecord {
        TabRecord(
            id: id, bookmark: bookmark, filePath: fileURL?.path, hasBuffer: needsBuffer, isDirty: isDirty,
            encoding: encoding, lineEnding: lineEnding, indentation: indentation,
            selectionLocation: selection.location, selectionLength: selection.length,
            fileModificationDate: fileModificationDate
        )
    }

    func startAccessing(_ url: URL) {
        stopAccessing()
        isAccessingSecurityScope = url.startAccessingSecurityScopedResource()
    }

    func stopAccessing() {
        if isAccessingSecurityScope, let fileURL { fileURL.stopAccessingSecurityScopedResource() }
        isAccessingSecurityScope = false
    }

    /// The real home folder; inside the sandbox NSHomeDirectory() points at the app container.
    static let realHome: String = {
        if let entry = getpwuid(getuid()), let dir = entry.pointee.pw_dir { return String(cString: dir) }
        return NSHomeDirectory()
    }()

    #if DEBUG
    /// Debug-only path prefixes to show differently, so demo recordings show tidy paths instead of
    /// the sandbox container.
    public static var debugPathAliases: [(from: String, to: String)] = []
    public static var realHomeForDebug: String { realHome }
    #endif

    static func abbreviate(_ path: String) -> String {
        var path = path
        #if DEBUG
        for alias in debugPathAliases where path.hasPrefix(alias.from) {
            path = alias.to + path.dropFirst(alias.from.count)
        }
        #endif
        return path.hasPrefix(realHome) ? "~" + path.dropFirst(realHome.count) : path
    }
}
