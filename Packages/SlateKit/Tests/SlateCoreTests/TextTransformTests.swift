import Foundation
import Testing
@testable import SlateCore

@Suite struct JSONTests {
    @Test func formatKeepsKeyOrderNumbersAndEscapes() throws {
        let input = #"{"b":1.50,"a":[true,null,"x\"y"],"e":{},"f":[],"n":-1e+3}"#
        let expected = """
        {
          "b": 1.50,
          "a": [
            true,
            null,
            "x\\"y"
          ],
          "e": {},
          "f": [],
          "n": -1e+3
        }
        """
        #expect(try JSON.format(input) == expected)
    }

    @Test func minifyRoundTrips() throws {
        let pretty = try JSON.format(#"{ "a" : [ 1, 2 ], "b" : "c d" }"#, indent: "\t")
        #expect(try JSON.minify(pretty) == #"{"a":[1,2],"b":"c d"}"#)
    }

    @Test func formatKeepsFinalLineBreak() throws {
        #expect(try JSON.format("[1]\n") == "[\n  1\n]\n")
    }

    @Test func commentsAreAllowedAndDropped() throws {
        #expect(try JSON.minify("{\n  // note\n  \"a\": 1 /* x */\n}") == #"{"a":1}"#)
    }

    @Test func errorsPointAtTheProblem() {
        let text = "{\n  \"a\": 1,\n  \"b\" 2\n}"
        #expect(throws: JSONError.self) { try JSON.parse(text) }
        do {
            _ = try JSON.parse(text)
        } catch {
            #expect(error.line == 3)
            #expect(error.column == 7)
            #expect((text as NSString).substring(from: error.offset).hasPrefix("2"))
        }
    }

    @Test func trailingCommaAndUnclosedStringAreReported() {
        for bad in ["[1, 2,]", #"{"a": 1,}"#, #"{"a": "b}"#, "", "{} x", "01x", "[1.]", "tru"] {
            #expect(throws: JSONError.self, "\(bad)") { try JSON.parse(bad) }
        }
    }

    /// A trailing comma is reported where it is, not at the bracket lines below.
    @Test func trailingCommaPointsAtTheComma() {
        let text = "[\n  {\"a\": 1},\n\n]"
        do {
            _ = try JSON.parse(text)
            Issue.record("Expected an error")
        } catch {
            #expect(error.line == 2)
            #expect(error.column == 11)
            #expect((text as NSString).substring(from: error.offset).hasPrefix(","))
        }
    }

    /// A missing comma is reported right after the value it should follow.
    @Test func missingCommaPointsAfterThePreviousValue() {
        let text = "[\n  {\"a\": 1}\n  {\"b\": 2}\n]"
        do {
            _ = try JSON.parse(text)
            Issue.record("Expected an error")
        } catch {
            #expect(error.line == 2)
            #expect(error.column == 11)
        }
    }

    @Test func errorColumnCountsCharactersNotBytes() {
        do {
            _ = try JSON.parse(#"["é", x]"#)
        } catch {
            #expect(error.column == 7)
            #expect(error.offset == 6)
        }
    }

    @Test func unescapeResolvesEscapes() {
        #expect(JSONValue.unescape(#"a\nbé"#) == "a\nbé")
    }
}

@Suite struct TextTransformTests {
    @Test func lineToolsKeepFinalLineBreak() throws {
        #expect(try TextTransform.sortLines.apply(to: "b\na10\na2\n") == "a2\na10\nb\n")
        #expect(try TextTransform.removeDuplicateLines.apply(to: "a\nb\na\nb") == "a\nb")
        #expect(try TextTransform.reverseLines.apply(to: "1\n2\n3") == "3\n2\n1")
        #expect(try TextTransform.trimTrailingWhitespace.apply(to: "a  \n\tb\t\n  \n") == "a\n\tb\n\n")
    }

    @Test func base64RoundTripsAndAcceptsURLSafeUnpadded() throws {
        #expect(try TextTransform.encodeBase64.apply(to: "Slate ✓") == "U2xhdGUg4pyT")
        #expect(try TextTransform.decodeBase64.apply(to: "U2xhdGUg4pyT") == "Slate ✓")
        #expect(try TextTransform.decodeBase64.apply(to: "PDw_Pz4-") == "<<??>>")
        #expect(throws: TextTransform.Failure.self) { try TextTransform.decodeBase64.apply(to: "not base64!") }
    }

    @Test func urlEncoding() throws {
        #expect(try TextTransform.encodeURL.apply(to: "a b&c=ü") == "a%20b%26c%3D%C3%BC")
        #expect(try TextTransform.decodeURL.apply(to: "a+b%26c") == "a b&c")
    }

    @Test func invalidJSONReportsOffset() {
        #expect(throws: TextTransform.Failure.self) { try TextTransform.formatJSON.apply(to: "{\"a\" 1}") }
        do {
            _ = try TextTransform.formatJSON.apply(to: "{\"a\" 1}")
        } catch {
            #expect(error.offset == 5)
            #expect(error.message.contains("line 1"))
        }
    }
}

@Suite struct BracketMatcherTests {
    private func match(_ text: String, caret: Int) -> [Int]? {
        BracketMatcher.match(in: text as NSString, caret: caret).map { [$0.bracket, $0.partner] }
    }

    @Test func matchesAfterAndBeforeCaret() {
        #expect(match("f(a[1])", caret: 7) == [6, 1])   // after the closing paren
        #expect(match("f(a[1])", caret: 1) == [1, 6])   // before the opening paren
        #expect(match("{ x }", caret: 0) == [0, 4])
    }

    @Test func skipsNestedPairs() {
        #expect(match("((()))", caret: 1) == [0, 5])
        #expect(match("{[()]}", caret: 6) == [5, 0])
    }

    @Test func noMatch() {
        #expect(match("abc", caret: 1) == nil)
        #expect(match("(abc", caret: 1) == nil)
        #expect(match("", caret: 0) == nil)
    }

    @Test func handlesSurrogatePairs() {
        // 😀 is two UTF-16 units.
        #expect(match("(😀)", caret: 4) == [3, 0])
    }
}
