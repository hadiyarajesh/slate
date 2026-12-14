import Foundation
import SlateCore

/// Everything needed to bring the window back after a quit or crash.
public struct SessionSnapshot: Codable, Sendable, Equatable {
    public var version = 1
    public var tabs: [TabRecord]
    public var selectedTabID: UUID?
    public var recentFiles: [RecentFile]
    /// The tab in the unfocused pane of a split, and which side has focus.
    public var splitTabID: UUID?
    public var splitFocusIsRight: Bool?

    public init(tabs: [TabRecord] = [], selectedTabID: UUID? = nil, recentFiles: [RecentFile] = [],
                splitTabID: UUID? = nil, splitFocusIsRight: Bool? = nil) {
        self.tabs = tabs
        self.selectedTabID = selectedTabID
        self.recentFiles = recentFiles
        self.splitTabID = splitTabID
        self.splitFocusIsRight = splitFocusIsRight
    }
}

public struct TabRecord: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    /// Security-scoped bookmark so a sandboxed app can reopen the file after relaunch.
    public var bookmark: Data?
    public var filePath: String?
    /// True when the tab's text lives in a buffer file (unsaved edits or an untitled tab).
    public var hasBuffer: Bool
    public var isDirty: Bool
    public var encoding: TextEncoding
    public var lineEnding: LineEnding
    public var indentation: Indentation
    public var selectionLocation: Int
    public var selectionLength: Int
    public var fileModificationDate: Date?
    /// The language picked in the status bar: nil means detect it, "plain" means no coloring.
    public var language: String?
    public var isPinned: Bool?
    public var isPreviewing: Bool?

    public init(
        id: UUID, bookmark: Data?, filePath: String?, hasBuffer: Bool, isDirty: Bool,
        encoding: TextEncoding, lineEnding: LineEnding, indentation: Indentation,
        selectionLocation: Int, selectionLength: Int, fileModificationDate: Date?,
        language: String? = nil, isPinned: Bool? = nil, isPreviewing: Bool? = nil
    ) {
        self.id = id
        self.bookmark = bookmark
        self.filePath = filePath
        self.hasBuffer = hasBuffer
        self.isDirty = isDirty
        self.encoding = encoding
        self.lineEnding = lineEnding
        self.indentation = indentation
        self.selectionLocation = selectionLocation
        self.selectionLength = selectionLength
        self.fileModificationDate = fileModificationDate
        self.language = language
        self.isPinned = isPinned
        self.isPreviewing = isPreviewing
    }
}

public struct RecentFile: Codable, Sendable, Equatable {
    public var path: String
    public var bookmark: Data

    public init(path: String, bookmark: Data) {
        self.path = path
        self.bookmark = bookmark
    }
}

/// Plain-file storage for the session: `session.json` plus one UTF-8 buffer file per unsaved tab.
/// Every write is atomic (temp file + rename), so a crash mid-write leaves the previous copy intact.
/// Methods are synchronous and thread-safe; callers choose the queue.
public struct SessionStore: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// `Library/Application Support/Slate/Session` inside the app's sandbox container when sandboxed.
    public static func defaultDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appending(path: "Slate/Session", directoryHint: .isDirectory)
    }

    private var snapshotURL: URL { directory.appending(path: "session.json") }
    private var buffersURL: URL { directory.appending(path: "Buffers", directoryHint: .isDirectory) }

    private func bufferURL(_ id: UUID) -> URL { buffersURL.appending(path: id.uuidString + ".txt") }

    public func loadSnapshot() -> SessionSnapshot? {
        guard let data = try? Data(contentsOf: snapshotURL) else { return nil }
        return try? JSONDecoder().decode(SessionSnapshot.self, from: data)
    }

    public func saveSnapshot(_ snapshot: SessionSnapshot) throws {
        try ensureDirectories()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(snapshot).write(to: snapshotURL, options: .atomic)
    }

    public func loadBuffer(_ id: UUID) -> String? {
        guard let data = try? Data(contentsOf: bufferURL(id)) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func saveBuffer(_ id: UUID, text: String) throws {
        try ensureDirectories()
        try Data(text.utf8).write(to: bufferURL(id), options: .atomic)
    }

    public func removeBuffer(_ id: UUID) {
        try? FileManager.default.removeItem(at: bufferURL(id))
    }

    /// Deletes buffer files that no tab refers to anymore.
    public func pruneBuffers(keeping ids: Set<UUID>) {
        let files = (try? FileManager.default.contentsOfDirectory(at: buffersURL, includingPropertiesForKeys: nil)) ?? []
        for file in files {
            let name = file.deletingPathExtension().lastPathComponent
            if let id = UUID(uuidString: name), !ids.contains(id) {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    private func ensureDirectories() throws {
        try FileManager.default.createDirectory(at: buffersURL, withIntermediateDirectories: true)
    }
}
