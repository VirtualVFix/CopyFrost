// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import CopyFrostCore

final class CN83ActivityTransformTests: XCTestCase {
    private func builtin(_ key: String, file: StaticString = #filePath, line: UInt = #line) throws -> BuiltinTransform {
        try XCTUnwrap(BuiltinTransform(rawValue: key), "Missing activity transform builtin.\(key)",
                      file: file, line: line)
    }

    private func check(_ key: String, _ input: String, _ expected: String,
                       file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(try BuiltinTransform(rawValue: key)?.apply(input), expected, "builtin.\(key)",
                       file: file, line: line)
    }

    func testBasicOrderAndExistingURLAndJSONActionsStayIntact() {
        let keys = ["terminalLayout", "colorFormat", "trimWhitespace", "stripRichText", "straightQuotes",
                    "jsonPretty", "jsonMinify", "base64Encode", "base64Decode", "urlDecode"]
        XCTAssertEqual(TransformConfig.empty.availableTransforms().prefix(10).map(\.id.rawValue),
                       keys.map { "builtin." + $0 })
        check("urlDecode", "Harbor%20cut.mp4", "Harbor cut.mp4")
        check("jsonPretty", #"{"name":"Bay"}"#, "{\n  \"name\": \"Bay\"\n}")
        check("jsonMinify", #"{ "caption": "Two words" }"#, #"{"caption":"Two words"}"#)
    }

    func testCodeAndPromptExamplesUseTheSuppliedText() {
        check("fence", "let open = true", "~~~\nlet open = true\n~~~")
        check("ansi", "\u{1B}[32mBuild succeeded\u{1B}[0m\nNext", "Build succeeded\nNext")
        check("prompt", "Prompt: Summarize\n## Format\nThree points",
              "## Instructions\nSummarize\n## Expected output\nThree points")
        check("context", "Harbor notes", "<context>\nHarbor notes\n</context>")
        check("extract", "Sample\n~~~swift\nlet open = true\n~~~", "let open = true")
        check("cleanmd", "## Review **captions**", "Review captions")
    }

    func testFencesPreserveIndentationAndDoNotCloseOnEmbeddedDelimiters() throws {
        let fence = try builtin("fence")
        let extract = try builtin("extract")
        let source = "    first\n~~~\n    last"
        XCTAssertEqual(try extract.apply(fence.apply(source)), source)
        check("extract", "First\n```swift\n    one\n```\nSecond\n~~~\ntwo\n~~~", "    one\n\ntwo")
        XCTAssertThrowsError(try extract.apply("Prose without a code block"))
        XCTAssertThrowsError(try extract.apply("~~~swift\nunfinished"))
    }

    func testWritingAndDocumentExamplesKeepParagraphBoundaries() {
        check("unwrap", "Check the first\r\nclip today.\r\n\r\nNew paragraph.",
              "Check the first clip today.\n\nNew paragraph.")
        check("hyphens", "sub-\ntitles and full-length clips", "subtitles and full-length clips")
        check("bullets", "- Intro\n\nCredits", "• Intro\n• Credits")
        check("quote", "Review\nat noon", "> Review\n> at noon")
        check("linkmd", "https://example.org", "[Example](https://example.org)")
        check("fileName", "Movies/Harbor cut.mp4", "Harbor cut.mp4")
        check("cite", "Coastlines.pdf", "Coastlines.pdf · Document")
    }

    func testDesignActionsUseOnlyTheProvidedFilenameOrColor() throws {
        check("imageMd", "Evening sail.jpg", "![Evening sail](Evening%20sail.jpg)")
        let css = try builtin("cssToken")
        let token = try css.apply("#12345680")
        XCTAssertTrue(token.hasPrefix("--"))
        XCTAssertTrue(token.hasSuffix(": #12345680;"))
        XCTAssertThrowsError(try css.apply("unknown color"))
    }

    func testDataActionsKeepFirstOccurrencesAndEscapeCells() {
        check("dedupe", "Pier\nPier\nBay\nPier", "Pier\nBay")
        check("sort", "Pier\nBay\nPier", "Bay\nPier\nPier")
        check("csv", "Name\tTime\nHarbor\t02:14", "Name,Time\nHarbor,02:14")
        check("csv", "Place\tNote\nPier, west\tSay \"hi\"", "Place,Note\n\"Pier, west\",\"Say \"\"hi\"\"\"")
        check("tablemd", "Name\tTime\tNotes\nPier\t01:08\tA|B",
              "| Name | Time | Notes |\n| --- | --- | --- |\n| Pier | 01:08 | A\\|B |")
    }

    func testMalformedLinksAndTablesCannotProduceMisleadingPreviews() throws {
        let link = try builtin("linkmd")
        XCTAssertThrowsError(try link.apply("ordinary prose"))
        XCTAssertThrowsError(try link.apply("https://example.org\nsecond line"))
        for key in ["csv", "tablemd"] {
            let table = try builtin(key)
            XCTAssertThrowsError(try table.apply("no columns"))
            XCTAssertThrowsError(try table.apply("A\tB\nmissing cell"))
        }
    }

    func testCaptionsConvertCueTimesWithoutRewritingDialogue() {
        let srt = "1\r\n00:00:02,400 --> 00:00:04,500\r\nHello, world.\r\n\r\n2\r\n00:00:06,500 --> 00:00:08,100\r\n42"
        check("timecode", srt, "2.4 seconds")
        check("timecode", "01:02:03.125", "3723.125 seconds")
        check("duration", "3661 seconds", "01:01:01")
        check("srt", srt, "WEBVTT\n\n1\n00:00:02.400 --> 00:00:04.500\nHello, world.\n\n2\n00:00:06.500 --> 00:00:08.100\n42")
        check("untimed", srt, "Hello, world.\n42")
        check("cueList", srt, "00:02.400  Hello, world.\n00:06.500  42")
        check("cueList", "00:02.400 --> 00:04.500\nWelcome.", "00:02.400  Welcome.")
    }

    func testMalformedCaptionsAndOutOfRangeTimesFailClosed() throws {
        let timecode = try builtin("timecode")
        XCTAssertThrowsError(try timecode.apply("00:61:05.000"))
        let srt = try builtin("srt")
        XCTAssertThrowsError(try srt.apply("1\n00:00:05,000 --> 00:00:04,000\nBackwards"))
        XCTAssertThrowsError(try srt.apply("Unrelated text"))
    }

    func testExpansionRespectsTheUTF8Limit() throws {
        let quote = try builtin("quote")
        let fits = String(repeating: "é", count: (TransformLimits.bytes - 2) / 2)
        XCTAssertEqual(try quote.apply(fits).utf8.count, TransformLimits.bytes)
        XCTAssertThrowsError(try quote.apply(fits + "x"))
        let dedupe = try builtin("dedupe")
        XCTAssertThrowsError(try dedupe.apply(String(repeating: "x\n", count: TransformLimits.bytes / 2 + 1)))
    }
}
