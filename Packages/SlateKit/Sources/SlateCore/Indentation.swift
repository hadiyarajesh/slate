import Foundation
import SlateResources

public struct Indentation: Hashable, Codable, Sendable {
    public var usesTabs: Bool
    public var width: Int

    public init(usesTabs: Bool, width: Int) {
        self.usesTabs = usesTabs
        self.width = max(1, width)
    }

    public static let `default` = Indentation(usesTabs: false, width: 4)

    /// What one indent level inserts.
    public var unit: String { usesTabs ? "\t" : String(repeating: " ", count: width) }

    public var label: String { usesTabs ? Strings.StatusBar.tabsWidth(width) : Strings.StatusBar.spacesWidth(width) }

    public static let menuChoices: [Indentation] = [
        Indentation(usesTabs: false, width: 2),
        Indentation(usesTabs: false, width: 4),
        Indentation(usesTabs: false, width: 8),
        Indentation(usesTabs: true, width: 4),
    ]

    /// Guesses the style from the first ~2,000 lines. Files with no indented lines get `fallback`.
    public static func detect(in text: String, fallback: Indentation = .default) -> Indentation {
        var tabLines = 0
        var spaceCounts: [Int] = []
        var linesSeen = 0
        // `maxSplits` leaves the rest of the text as one last element; skip it, or a huge file
        // gets its whole remainder counted character by character.
        for line in text.split(separator: "\n", maxSplits: 2000, omittingEmptySubsequences: true).prefix(2000) {
            linesSeen += 1
            if line.first == "\t" {
                tabLines += 1
            } else if line.first == " " {
                let count = line.prefix(while: { $0 == " " }).count
                // Skip lines that are only whitespace and single-space continuations (e.g. " * " in comments).
                if count >= 2, count < line.count { spaceCounts.append(count) }
            }
        }
        if tabLines == 0 && spaceCounts.isEmpty { return fallback }
        if tabLines > spaceCounts.count { return Indentation(usesTabs: true, width: fallback.width) }

        let total = Double(spaceCounts.count)
        let byFour = Double(spaceCounts.filter { $0 % 4 == 0 }.count) / total
        let byTwo = Double(spaceCounts.filter { $0 % 2 == 0 }.count) / total
        if byFour >= 0.8 && spaceCounts.contains(where: { $0 == 4 }) { return Indentation(usesTabs: false, width: 4) }
        if byTwo >= 0.8 { return Indentation(usesTabs: false, width: 2) }
        return Indentation(usesTabs: false, width: 4)
    }
}
