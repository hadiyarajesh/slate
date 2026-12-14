import Foundation

/// Finds the bracket that pairs with the one next to the caret: (), [] or {}.
public enum BracketMatcher {
    /// How far to look for the partner, in UTF-16 units, so huge files stay fast.
    public static let searchLimit = 20_000

    /// The bracket beside `caret` and its partner, or nil when the caret isn't next to a bracket
    /// or the partner is missing or too far away. A bracket just before the caret wins, as after
    /// typing a closing one.
    public static func match(in text: NSString, caret: Int) -> (bracket: Int, partner: Int)? {
        for position in [caret - 1, caret] where position >= 0 && position < text.length {
            let character = text.character(at: position)
            if let partner = partner(of: character, at: position, in: text) {
                return (position, partner)
            }
        }
        return nil
    }

    private static let pairs: [(open: unichar, close: unichar)] = [
        (0x28, 0x29),  // ( )
        (0x5B, 0x5D),  // [ ]
        (0x7B, 0x7D),  // { }
    ]

    private static func partner(of character: unichar, at position: Int, in text: NSString) -> Int? {
        if let pair = pairs.first(where: { $0.open == character }) {
            return scan(text, from: position + 1, step: 1, same: pair.open, target: pair.close)
        }
        if let pair = pairs.first(where: { $0.close == character }) {
            return scan(text, from: position - 1, step: -1, same: pair.close, target: pair.open)
        }
        return nil
    }

    private static func scan(_ text: NSString, from start: Int, step: Int, same: unichar, target: unichar) -> Int? {
        let end = step > 0 ? min(text.length, start + searchLimit) : max(-1, start - searchLimit)
        var depth = 0
        var index = start
        while index != end {
            let character = text.character(at: index)
            if character == same {
                depth += 1
            } else if character == target {
                if depth == 0 { return index }
                depth -= 1
            }
            index += step
        }
        return nil
    }
}
