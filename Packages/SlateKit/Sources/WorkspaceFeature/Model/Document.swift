import AppKit
import EditorKit
import Observation
import PreviewFeature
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
    public internal(set) var languageChoice: LanguageChoice = .automatic
    /// What the text looks like, from its file name or, failing that, its first lines.
    public internal(set) var detectedLanguage: SyntaxLanguage?
    public internal(set) var isPinned = false
    /// Showing the rendered preview instead of the text (JSON and Markdown only).
    public internal(set) var isPreviewing = false
    /// Bumped whenever the preview should read the text again.
    public internal(set) var previewRevision = 0

    @ObservationIgnored var bookmark: Data?
    @ObservationIgnored var fileModificationDate: Date?
    @ObservationIgnored var isAccessingSecurityScope = false
    @ObservationIgnored var editor: EditorController?
    /// A second view of this tab's text while it fills both sides of a split.
    @ObservationIgnored var mirror: EditorController?
    @ObservationIgnored var pendingText: String?
    @ObservationIgnored var pendingLineIndex: LineIndex?
    @ObservationIgnored var pendingSelection = NSRange(location: 0, length: 0)

    init(id: UUID = UUID()) {
        self.id = id
    }

    public var displayName: String { fileURL?.lastPathComponent ?? untitledTitle }

    public var kindName: String { FileKind.displayName(for: fileURL) }

    /// The language colored in the editor, if any.
    public var language: SyntaxLanguage? {
        switch languageChoice {
        case .automatic: detectedLanguage
        case .plain: nil
        case .language(let language): language
        }
    }

    /// What the tab can be previewed as, if anything.
    public var previewKind: PreviewKind? { PreviewKind(language) }

    /// Whether the preview is what's on screen right now.
    public var showsPreview: Bool { isPreviewing && previewKind != nil }

    /// Re-detects the language; returns true if it changed.
    @discardableResult
    func detectLanguage() -> Bool {
        let detected = fileURL.flatMap { SyntaxLanguage.forFileName($0.lastPathComponent) } ?? SyntaxLanguage.sniff(textPrefix(4000))
        guard detected != detectedLanguage else { return false }
        detectedLanguage = detected
        return true
    }

    /// The start of the text, without copying the rest of it.
    func textPrefix(_ length: Int) -> String {
        if let storage = editor?.textView.textStorage?.mutableString {
            return storage.substring(to: min(length, storage.length))
        }
        return String((pendingText ?? "").prefix(length))
    }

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

    /// The text without copying it, for searching.
    var searchableText: NSString {
        editor?.textView.textStorage?.mutableString ?? (pendingText ?? "") as NSString
    }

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
            fileModificationDate: fileModificationDate,
            language: languageChoice.recordValue, isPinned: isPinned ? true : nil,
            isPreviewing: isPreviewing ? true : nil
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

public enum LanguageChoice: Hashable, Sendable {
    case automatic, plain, language(SyntaxLanguage)

    var recordValue: String? {
        switch self {
        case .automatic: nil
        case .plain: "plain"
        case .language(let language): language.rawValue
        }
    }

    init(recordValue: String?) {
        switch recordValue {
        case nil: self = .automatic
        case "plain": self = .plain
        case let value?: self = SyntaxLanguage(rawValue: value).map(LanguageChoice.language) ?? .automatic
        }
    }
}
