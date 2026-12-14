import Foundation
import SlateResources

/// A language Slate can color. Each one is a small hand-written scanner (see `SyntaxScanner`), not
/// a full parser: fast enough to run on every visible line as you scroll and type.
public enum SyntaxLanguage: String, CaseIterable, Codable, Sendable {
    case json, markdown, sql, shell, python, javascript, swift, kotlin, yaml, html, log

    public var displayName: String {
        switch self {
        case .json: "JSON"
        case .markdown: "Markdown"
        case .sql: "SQL"
        case .shell: Strings.Language.shell
        case .python: "Python"
        case .javascript: "JavaScript / TypeScript"
        case .swift: "Swift"
        case .kotlin: "Kotlin / Java"
        case .yaml: "YAML"
        case .html: "HTML / XML"
        case .log: Strings.Language.log
        }
    }

    /// The language for a file name, or nil when the extension isn't one Slate colors.
    public static func forFileName(_ name: String) -> SyntaxLanguage? {
        let lower = name.lowercased()
        if let byName = fileNames[lower] { return byName }
        let ext = (lower as NSString).pathExtension
        return ext.isEmpty ? nil : extensions[ext]
    }

    private static let fileNames: [String: SyntaxLanguage] = [
        ".bashrc": .shell, ".zshrc": .shell, ".profile": .shell, ".bash_profile": .shell, ".zprofile": .shell,
        ".env": .shell, "dockerfile": .shell, "makefile": .shell, "podfile": .shell, "gemfile": .shell,
    ]

    private static let extensions: [String: SyntaxLanguage] = {
        var map: [String: SyntaxLanguage] = [:]
        let table: [(SyntaxLanguage, [String])] = [
            (.json, ["json", "jsonc", "json5", "geojson", "webmanifest", "har"]),
            (.markdown, ["md", "markdown", "mdown", "mkd", "mdx"]),
            (.sql, ["sql", "psql", "ddl"]),
            (.shell, ["sh", "bash", "zsh", "command", "env", "fish"]),
            (.python, ["py", "pyw", "pyi"]),
            (.javascript, ["js", "mjs", "cjs", "jsx", "ts", "tsx", "mts", "cts"]),
            (.swift, ["swift"]),
            (.kotlin, ["kt", "kts", "java", "gradle"]),
            (.yaml, ["yml", "yaml"]),
            (.html, ["html", "htm", "xhtml", "xml", "svg", "plist", "xib", "storyboard", "vue"]),
            (.log, ["log"]),
        ]
        for (language, exts) in table { for ext in exts { map[ext] = language } }
        return map
    }()

    /// Guesses the language of text with no telling file name, from its first lines. Only clear
    /// signals count: plain notes should stay plain.
    public static func sniff(_ text: String) -> SyntaxLanguage? {
        let head = String(text.prefix(4000))
        let lines = head.split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard let first = lines.first else { return nil }

        if first.hasPrefix("#!") {
            if first.contains("python") { return .python }
            if first.contains("node") || first.contains("deno") || first.contains("bun") { return .javascript }
            if first.contains("swift") { return .swift }
            return .shell
        }
        if first.hasPrefix("{") || first.hasPrefix("[") {
            let trimmed = head.trimmingCharacters(in: .whitespacesAndNewlines)
            if first.hasPrefix("{") || trimmed.contains("{") || trimmed.contains("\"") { return .json }
        }
        let lowerFirst = first.lowercased()
        if lowerFirst.hasPrefix("<?xml") || lowerFirst.hasPrefix("<!doctype") || lowerFirst.hasPrefix("<html") || lowerFirst.hasPrefix("<svg") {
            return .html
        }

        // SQL: the first statement, skipping comment lines, has to read like SQL ("SELECT … FROM").
        if let index = lines.firstIndex(where: { !$0.hasPrefix("--") }) {
            let word = lines[index].prefix { $0.isLetter }.uppercased()
            if let companions = sqlStarts[word] {
                let statement = " " + lines[index...].prefix(6).joined(separator: " ").uppercased() + " "
                if companions.contains(where: { statement.contains(" \($0) ") || statement.contains(" \($0)(") }) { return .sql }
            }
        }

        // Logs: several of the first lines start with a time and carry a level.
        let sample = lines.prefix(8)
        let logLines = sample.filter { line in
            guard let c = line.first, c.isNumber || c == "[" else { return false }
            return logLevels.contains { line.contains($0) }
        }
        if logLines.count >= 2 || (sample.count == 1 && logLines.count == 1) { return .log }

        if first.hasPrefix("# ") || first.hasPrefix("## ") || lines.contains(where: { $0.hasPrefix("```") }) { return .markdown }
        if first == "---" { return .yaml }
        return nil
    }

    /// Statement starts, each with words one of which must follow for the text to count as SQL.
    private static let sqlStarts: [String: [String]] = [
        "SELECT": ["FROM"], "INSERT": ["INTO"], "UPDATE": ["SET"], "DELETE": ["FROM"],
        "CREATE": ["TABLE", "INDEX", "VIEW", "DATABASE", "SCHEMA", "FUNCTION", "TRIGGER"],
        "ALTER": ["TABLE"], "DROP": ["TABLE", "INDEX", "VIEW", "DATABASE"], "WITH": ["AS"],
        "EXPLAIN": ["SELECT"], "TRUNCATE": ["TABLE"],
    ]
    private static let logLevels = [" INFO", " ERROR", " WARN", " DEBUG", " TRACE", " FATAL", "[INFO]", "[ERROR]", "[WARN]", "[DEBUG]"]
}
