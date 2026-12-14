import Foundation

/// Start offsets (UTF-16, as NSString and NSTextView count) of every line in a text.
/// Built once per document and patched on each edit, so line numbers stay cheap on huge files.
public struct LineIndex: Sendable, Equatable {
    /// Always starts with 0. `lineStarts[n]` is where line n (0-based) begins.
    public private(set) var lineStarts: [Int]

    public init(lineStarts: [Int] = [0]) {
        self.lineStarts = lineStarts.isEmpty ? [0] : lineStarts
    }

    /// Scans the text for `\n` using NSString's native search, which is fast even in debug builds.
    public init(string: NSString) {
        var starts = [0]
        starts.reserveCapacity(max(16, string.length / 40))
        let length = string.length
        var location = 0
        while location < length {
            let found = string.range(of: "\n", options: .literal, range: NSRange(location: location, length: length - location))
            if found.location == NSNotFound { break }
            starts.append(found.location + 1)
            location = found.location + 1
        }
        self.lineStarts = starts
    }

    /// Scans the UTF-8 bytes of a native string, counting UTF-16 units as it goes. About four
    /// times faster than searching an NSString, which matters when opening very large files.
    public init(text: String) {
        var text = text
        var starts = [0]
        text.withUTF8 { bytes in
            starts.reserveCapacity(max(16, bytes.count / 40))
            var utf16 = 0
            for byte in bytes {
                // Every byte except a continuation byte starts a scalar; four-byte scalars take
                // two UTF-16 units (a surrogate pair).
                if byte & 0xC0 != 0x80 { utf16 &+= byte >= 0xF0 ? 2 : 1 }
                if byte == 0x0A { starts.append(utf16) }
            }
        }
        self.lineStarts = starts
    }

    public var lineCount: Int { lineStarts.count }

    /// 0-based line containing `offset`.
    public func line(at offset: Int) -> Int {
        // Last start that is <= offset.
        var low = 0, high = lineStarts.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if lineStarts[mid] <= offset { low = mid } else { high = mid - 1 }
        }
        return low
    }

    public func start(ofLine line: Int) -> Int {
        lineStarts[min(max(0, line), lineStarts.count - 1)]
    }

    /// Patches the index after replacing `oldLength` characters at `location` with `newLength`
    /// characters. `newBreaks` are the absolute offsets of `\n` inside the inserted text.
    public mutating func applyEdit(location: Int, oldLength: Int, newLength: Int, newBreaks: [Int]) {
        let oldEnd = location + oldLength
        let delta = newLength - oldLength
        // Line starts strictly inside (location, oldEnd] came from line breaks that were replaced.
        let removeFrom = firstIndex(greaterThan: location)
        let removeTo = firstIndex(greaterThan: oldEnd)
        if delta != 0 {
            for i in removeTo..<lineStarts.count { lineStarts[i] += delta }
        }
        lineStarts.replaceSubrange(removeFrom..<removeTo, with: newBreaks.map { $0 + 1 })
    }

    private func firstIndex(greaterThan value: Int) -> Int {
        var low = 0, high = lineStarts.count
        while low < high {
            let mid = (low + high) / 2
            if lineStarts[mid] > value { high = mid } else { low = mid + 1 }
        }
        return low
    }
}
