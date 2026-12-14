import Foundation
import Testing
@testable import SlateCore

/// Renders tokens as "kind:text" so expectations read like the source.
private func colored(_ language: SyntaxLanguage, _ text: String) -> [[String]] {
    let lines = text.components(separatedBy: "\n")
    return SyntaxScanner(language: language).scanLines(text).enumerated().map { index, tokens in
        let line = lines[index] as NSString
        return tokens.map { "\($0.kind):\(line.substring(with: NSRange(location: $0.location, length: $0.length)))" }
    }
}

@Suite struct SyntaxScannerTests {
    @Test func swiftKeywordsTypesStringsAndComments() {
        let result = colored(.swift, #"let name: String = "Slate" // app"#)
        #expect(result[0] == ["keyword:let", "type:String", #"string:"Slate""#, "comment:// app"])
    }

    @Test func blockCommentSpansLines() {
        let result = colored(.kotlin, "val a = 1 /* start\nstill comment\nend */ val b")
        #expect(result[0] == ["keyword:val", "number:1", "comment:/* start"])
        #expect(result[1] == ["comment:still comment"])
        #expect(result[2] == ["comment:end */", "keyword:val"])
    }

    @Test func pythonTripleQuotesAndDecorators() {
        let result = colored(.python, "@cache\ndef f():\n    \"\"\"Doc\n    more\"\"\"\n    return None")
        #expect(result[0] == ["annotation:@cache"])
        #expect(result[1] == ["keyword:def"])
        #expect(result[2] == [#"string:"""Doc"#])
        #expect(result[3] == [#"string:    more""""#])
        #expect(result[4] == ["keyword:return", "number:None"])
    }

    @Test func javascriptTemplateStringSpansLines() {
        let result = colored(.javascript, "const s = `a\nb` + x")
        #expect(result[0] == ["keyword:const", "string:`a"])
        #expect(result[1] == ["string:b`"])
    }

    @Test func sqlIsCaseInsensitiveWithDoubledQuotes() {
        let result = colored(.sql, "-- users\nselect count(*) from users where name = 'O''Brien'")
        #expect(result[0] == ["comment:-- users"])
        #expect(result[1] == ["keyword:select", "type:count", "keyword:from", "keyword:where", "string:'O''Brien'"])
    }

    @Test func shellVariablesAndComments() {
        let result = colored(.shell, #"echo "$HOME" ${PATH} a#b # note"#)
        #expect(result[0] == ["type:echo", #"string:"$HOME""#, "variable:${PATH}", "comment:# note"])
    }

    @Test func jsonKeysValuesAndNumbers() {
        let result = colored(.json, #"{"id": 1042, "total": -12.5e3, "paid": true, "note": null, "tag": "x"}"#)
        #expect(result[0] == [#"key:"id""#, "number:1042", #"key:"total""#, "number:-12.5e3", #"key:"paid""#, "keyword:true", #"key:"note""#, "keyword:null", #"key:"tag""#, #"string:"x""#])
    }

    @Test func yamlKeysValuesAndComments() {
        let result = colored(.yaml, "name: slate # app\n- port: 8080\nenabled: yes")
        #expect(result[0] == ["key:name", "comment:# app"])
        #expect(result[1] == ["keyword:-", "key:port", "number:8080"])
        #expect(result[2] == ["key:enabled", "keyword:yes"])
    }

    @Test func markdownHeadingsListsCodeAndFences() {
        let result = colored(.markdown, "# Title\n- item with `code` and **bold**\n```swift\nlet x\n```\nafter")
        #expect(result[0] == ["heading:# Title"])
        #expect(result[1] == ["keyword:-", "code:`code`", "emphasis:**bold**"])
        #expect(result[2] == ["code:```swift"])
        #expect(result[3] == ["code:let x"])
        #expect(result[4] == ["code:```"])
        #expect(result[5] == [])
    }

    @Test func markdownIgnoresSnakeCase() {
        #expect(colored(.markdown, "use snake_case_names here")[0] == [])
    }

    @Test func htmlTagsAttributesAndMultilineTags() {
        let result = colored(.html, "<a href=\"/x\"\n   class='y'>Hi &amp; bye</a>")
        #expect(result[0] == ["tag:<a", "attribute:href", #"string:"/x""#])
        #expect(result[1] == ["attribute:class", "string:'y'", "tag:>", "number:&amp;", "tag:</a", "tag:>"])
    }

    @Test func logTimestampsLevelsAndNumbers() {
        let result = colored(.log, "09:42:17 ERROR Timeout after 5000 ms\n2026-12-13T09:41:02Z WARN cache")
        #expect(result[0] == ["timestamp:09:42:17", "logError:ERROR", "number:5000"])
        #expect(result[1] == ["timestamp:2026-12-13T09:41:02Z", "logWarning:WARN"])
    }

    @Test func detectsLanguageFromFileName() {
        #expect(SyntaxLanguage.forFileName("App.swift") == .swift)
        #expect(SyntaxLanguage.forFileName("index.TSX") == .javascript)
        #expect(SyntaxLanguage.forFileName(".zshrc") == .shell)
        #expect(SyntaxLanguage.forFileName("notes.txt") == nil)
    }

    @Test func sniffsUntitledText() {
        #expect(SyntaxLanguage.sniff("{\n  \"a\": 1\n}") == .json)
        #expect(SyntaxLanguage.sniff("-- Pro users\nSELECT id FROM users") == .sql)
        #expect(SyntaxLanguage.sniff("#!/usr/bin/env python3\nprint(1)") == .python)
        #expect(SyntaxLanguage.sniff("09:41:02 INFO Starting\n09:41:03 ERROR Boom") == .log)
        #expect(SyntaxLanguage.sniff("# Release checklist\n- one") == .markdown)
        #expect(SyntaxLanguage.sniff("Weekend trip\n\n- Book the train to Pune") == nil)
        #expect(SyntaxLanguage.sniff("Select the blue one") == nil)
    }
}


@Suite struct LineIndexFastScanTests {
    @Test func matchesNSStringScan() {
        for text in ["", "a", "\n", "a\nb", "a\n\n", "é\n😀x\nend", "日本語\n\ttab\n", String(repeating: "line 🎉\n", count: 50)] {
            #expect(LineIndex(text: text) == LineIndex(string: text as NSString), "\(text.debugDescription)")
        }
    }
}
