import Foundation
import Testing
@testable import SlateCore

@Suite struct TextCodecTests {
    @Test func decodesPlainUTF8() throws {
        let result = try TextCodec.decode(Data("héllo\nworld".utf8))
        #expect(result.text == "héllo\nworld")
        #expect(result.encoding == .utf8)
        #expect(result.lineEnding == .lf)
    }

    @Test func normalizesCRLFAndRestoresItOnEncode() throws {
        let result = try TextCodec.decode(Data("a\r\nb\r\nc".utf8))
        #expect(result.text == "a\nb\nc")
        #expect(result.lineEnding == .crlf)
        let data = try TextCodec.encode(result.text, encoding: result.encoding, lineEnding: result.lineEnding)
        #expect(String(data: data, encoding: .utf8) == "a\r\nb\r\nc")
    }

    @Test func keepsUTF8BOM() throws {
        let data = Data([0xEF, 0xBB, 0xBF]) + Data("hi".utf8)
        let result = try TextCodec.decode(data)
        #expect(result.text == "hi")
        #expect(result.encoding.hasBOM)
        #expect(try TextCodec.encode(result.text, encoding: result.encoding, lineEnding: .lf) == data)
    }

    @Test func decodesUTF16LEWithBOM() throws {
        let data = Data([0xFF, 0xFE]) + "ok".data(using: .utf16LittleEndian)!
        let result = try TextCodec.decode(data)
        #expect(result.text == "ok")
        #expect(result.encoding.encoding == .utf16LittleEndian)
    }

    @Test func fallsBackForLatin1Bytes() throws {
        let data = Data([0x63, 0x61, 0x66, 0xE9]) // "café" in Latin-1 / CP1252
        let result = try TextCodec.decode(data)
        #expect(result.text == "café")
        #expect(result.encoding.encoding != .utf8)
    }

    @Test func rejectsBinary() {
        #expect(throws: TextCodecError.binary) { try TextCodec.decode(Data([0x50, 0x4B, 0x03, 0x00, 0x00, 0x01])) }
    }

    @Test func refusesLossyEncode() {
        #expect(throws: TextCodecError.self) { try TextCodec.encode("emoji 🙂", encoding: TextEncoding(.isoLatin1), lineEnding: .lf) }
    }
}

@Suite struct LineIndexTests {
    private func rebuilt(_ text: String) -> LineIndex { LineIndex(string: text as NSString) }

    @Test func buildsStarts() {
        #expect(rebuilt("a\nbc\n\nd").lineStarts == [0, 2, 5, 6])
        #expect(rebuilt("").lineStarts == [0])
    }

    @Test func findsLines() {
        let index = rebuilt("a\nbc\n\nd")
        #expect(index.line(at: 0) == 0)
        #expect(index.line(at: 2) == 1)
        #expect(index.line(at: 4) == 1)
        #expect(index.line(at: 5) == 2)
        #expect(index.line(at: 7) == 3)
    }

    @Test(arguments: [
        ("one\ntwo\nthree", NSRange(location: 3, length: 0), "\nnew"),
        ("one\ntwo\nthree", NSRange(location: 2, length: 6), "X"),
        ("one\ntwo\nthree", NSRange(location: 0, length: 13), "a\nb\n"),
        ("one\ntwo\nthree", NSRange(location: 7, length: 1), ""),
        ("\n\n\n", NSRange(location: 1, length: 1), "\n\n"),
    ])
    func patchesMatchRebuild(text: String, range: NSRange, replacement: String) {
        var index = rebuilt(text)
        let newText = (text as NSString).replacingCharacters(in: range, with: replacement)
        let inserted = replacement as NSString
        var breaks: [Int] = []
        for i in 0..<inserted.length where inserted.character(at: i) == 10 { breaks.append(range.location + i) }
        index.applyEdit(location: range.location, oldLength: range.length, newLength: inserted.length, newBreaks: breaks)
        #expect(index == rebuilt(newText))
    }
}

@Suite struct DetectionTests {
    @Test func detectsIndentation() {
        #expect(Indentation.detect(in: "a\n\tb\n\tc") == Indentation(usesTabs: true, width: 4))
        #expect(Indentation.detect(in: "{\n  a\n    b\n  c\n}") == Indentation(usesTabs: false, width: 2))
        #expect(Indentation.detect(in: "x\n    y\n        z") == Indentation(usesTabs: false, width: 4))
        #expect(Indentation.detect(in: "plain text") == .default)
    }

    @Test func namesUntitledTabs() {
        #expect(UntitledTitle.make(from: "\n  deploy notes \nmore") == "deploy notes")
        #expect(UntitledTitle.make(from: "   \n") == "Untitled")
        #expect(UntitledTitle.suggestedFileName(from: "notes: today") == "notes  today.txt")
        #expect(UntitledTitle.suggestedFileName(from: "config.json") == "config.json")
    }

    @Test func namesFileKinds() {
        #expect(FileKind.displayName(for: nil) == "Plain Text")
        #expect(FileKind.displayName(for: URL(filePath: "/tmp/a.json")).contains("JSON"))
    }
}
