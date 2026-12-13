import Foundation
import UniformTypeIdentifiers
import SlateResources

public enum FileKind {
    /// Human-readable file type, e.g. "Markdown", "JSON", "Shell Script". Untitled tabs are "Plain Text".
    public static func displayName(for url: URL?) -> String {
        guard let url, !url.pathExtension.isEmpty,
              let type = UTType(filenameExtension: url.pathExtension),
              let description = type.localizedDescription, !type.isDynamic
        else { return Strings.StatusBar.plainText }
        return description.prefix(1).uppercased() + description.dropFirst()
    }
}

public enum UntitledTitle {
    /// Names an untitled tab after its first non-empty line, like Sublime.
    public static func make(from text: String, limit: Int = 40) -> String {
        for line in text.split(separator: "\n", maxSplits: 20, omittingEmptySubsequences: true) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty {
                return trimmed.count > limit ? String(trimmed.prefix(limit)) + "…" : trimmed
            }
        }
        return Strings.Tabs.untitled
    }

    /// A file name suggested in the Save panel for an untitled tab.
    public static func suggestedFileName(from text: String) -> String {
        let title = make(from: text, limit: 60).replacingOccurrences(of: "…", with: "")
        guard title != Strings.Tabs.untitled else { return "\(Strings.Tabs.untitled).txt" }
        let cleaned = title.components(separatedBy: CharacterSet(charactersIn: "/:\\?%*|\"<>")).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        let extensionLength = (cleaned as NSString).pathExtension.count
        let hasExtension = (1...5).contains(extensionLength) && !cleaned.contains(" ")
        return hasExtension ? cleaned : cleaned + ".txt"
    }
}
