// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

/// feature-06: the pure-Swift built-in transforms. Each `apply` is a total or
/// throwing function on a String and constructs NO JSContext, so the common paste path
/// never touches JavaScriptCore. These cases lock the correct output on representative
/// input and prove the throwing decoders reject malformed input (the caller then falls
/// back to the untransformed text, never a garbage paste).
final class TransformBuiltinTests: XCTestCase {

    // 1. Trim & collapse: trim each line's ends, collapse internal space/tab runs to one
    // space, keep line breaks (the ux #12 console-paste headline). Leading whitespace on a
    // line is trimmed too (split omits the leading empty run), which is the point of "trim".
    func testTrimCollapsesInternalRunsKeepsLineBreaks() throws {
        let input = "const  x  =  run();\n    return x"
        XCTAssertEqual(try BuiltinTransform.trimWhitespace.apply(input),
                       "const x = run();\nreturn x")
    }

    // 2. Trim is a no-op on already-clean text (no over-collapsing single spaces).
    func testTrimIsNoOpOnAlreadyClean() throws {
        let clean = "already clean text\nsecond line"
        XCTAssertEqual(try BuiltinTransform.trimWhitespace.apply(clean), clean)
    }

    // 3. Strip rich text is the IDENTITY on the string: the rich-format drop is the
    // plain-text-only write's job (decision 5), this entry is the explicit "give me plain
    // text" lever, so the string itself must come back verbatim.
    func testStripRichTextIsIdentityOnString() throws {
        let input = "Some text with  spacing  and \"quotes\" kept"
        XCTAssertEqual(try BuiltinTransform.stripRichText.apply(input), input)
    }

    // 4. Smart -> straight maps all four curly quotes; dashes are left alone (out of scope).
    func testStraightQuotesMapsAllFourCurly() throws {
        let input = "\u{201C}double\u{201D} and \u{2018}single\u{2019} \u{2014} dash kept"
        XCTAssertEqual(try BuiltinTransform.straightQuotes.apply(input),
                       "\"double\" and 'single' \u{2014} dash kept",
                       "all four curly quotes straighten; the em dash is untouched")
    }

    // 5. JSON pretty-print parses and re-serializes with sorted keys (deterministic).
    func testJSONPrettyReformatsAndSortsKeys() throws {
        let out = try BuiltinTransform.jsonPretty.apply(#"{"b":1,"a":2}"#)
        // Sorted keys + pretty printing: "a" precedes "b", and the output is multi-line.
        XCTAssertTrue(out.contains("\n"), "pretty output is multi-line")
        let aIndex = try XCTUnwrap(out.range(of: "\"a\""))
        let bIndex = try XCTUnwrap(out.range(of: "\"b\""))
        XCTAssertLessThan(aIndex.lowerBound, bIndex.lowerBound, "keys are sorted (a before b)")
        // Round-trips back to the same object.
        let reparsed = try JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Int]
        XCTAssertEqual(reparsed, ["a": 2, "b": 1])
    }

    // 6. JSON minify compacts pretty input to no insignificant whitespace.
    func testJSONMinifyCompacts() throws {
        let pretty = "{\n  \"a\" : 1,\n  \"b\" : 2\n}"
        let out = try BuiltinTransform.jsonMinify.apply(pretty)
        XCTAssertFalse(out.contains("\n"), "minified output has no line breaks")
        XCTAssertFalse(out.contains("  "), "minified output has no runs of spaces")
        let reparsed = try JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Int]
        XCTAssertEqual(reparsed, ["a": 1, "b": 2])
    }

    // 7. JSON pretty throws on invalid JSON (the caller falls back to the original paste).
    func testJSONPrettyThrowsOnInvalid() {
        XCTAssertThrowsError(try BuiltinTransform.jsonPretty.apply("{not json")) { error in
            assertBadInput(error)
        }
    }

    // 8. Base64 encode then decode round-trips back to the original (incl. UTF-8 content).
    func testBase64EncodeRoundTrips() throws {
        let original = "héllo, world! \u{1F510}"
        let encoded = try BuiltinTransform.base64Encode.apply(original)
        XCTAssertEqual(encoded, Data(original.utf8).base64EncodedString())
        XCTAssertEqual(try BuiltinTransform.base64Decode.apply(encoded), original)
    }

    // 9. Base64 decode throws on non-base64 input.
    func testBase64DecodeThrowsOnNonBase64() {
        XCTAssertThrowsError(try BuiltinTransform.base64Decode.apply("!!!")) { error in
            assertBadInput(error)
        }
    }

    // 10. Valid base64 whose bytes are not UTF-8 throws (never a garbage/replacement string).
    // "/w==" is the base64 of the single byte 0xFF, which is not valid UTF-8.
    func testBase64DecodeThrowsOnNonUTF8() {
        XCTAssertEqual(Data([0xFF]).base64EncodedString(), "/w==", "precondition: /w== is base64 of 0xFF")
        XCTAssertThrowsError(try BuiltinTransform.base64Decode.apply("/w==")) { error in
            assertBadInput(error, "non-UTF-8 bytes must throw, not yield a replacement-character string")
        }
    }

    // 11. URL decode resolves percent escapes ("%20" -> space, "%2B" -> "+").
    func testURLDecodeDecodesPercentEscapes() throws {
        XCTAssertEqual(try BuiltinTransform.urlDecode.apply("a%20b%2Bc"), "a b+c")
    }

    // 12. URL decode throws on a malformed (dangling) percent escape.
    func testURLDecodeThrowsOnMalformed() {
        XCTAssertThrowsError(try BuiltinTransform.urlDecode.apply("a%")) { error in
            assertBadInput(error)
        }
    }

    /// `BuiltinTransform.TransformError` has a single case and no Equatable conformance, so
    /// assert via a case match rather than ==.
    private func assertBadInput(_ error: Error, _ message: String = "expected TransformError.badInput",
                                file: StaticString = #filePath, line: UInt = #line) {
        guard case .badInput = error as? BuiltinTransform.TransformError else {
            return XCTFail("\(message) (got \(error))", file: file, line: line)
        }
    }

    // 13. Every built-in has a non-empty title and a "builtin."-prefixed id: this pins the
    // menu set so a new built-in cannot ship without an id/title, and a rename of the
    // namespace is caught here (persisted rule ids depend on these strings).
    func testEveryBuiltinHasIDAndTitle() {
        XCTAssertEqual(BuiltinTransform.basic, [
            .terminalLayout, .colorFormat, .trimWhitespace, .stripRichText, .straightQuotes,
            .jsonPretty, .jsonMinify, .base64Encode, .base64Decode, .urlDecode
        ])
        XCTAssertEqual(Array(BuiltinTransform.allCases.prefix(10)), BuiltinTransform.basic)
        XCTAssertEqual(BuiltinTransform.allCases.count, 34)
        for builtin in BuiltinTransform.allCases {
            XCTAssertFalse(builtin.title.isEmpty, "\(builtin) has a non-empty title")
            XCTAssertTrue(builtin.id.rawValue.hasPrefix("builtin."),
                          "\(builtin) id is namespaced: \(builtin.id.rawValue)")
            XCTAssertEqual(builtin.id.rawValue, "builtin.\(builtin.rawValue)",
                           "the id is builtin.<rawValue>, the persisted rule key")
        }
        // The ids are unique across the set (no two built-ins collide on a rule key).
        let ids = Set(BuiltinTransform.allCases.map(\.id.rawValue))
        XCTAssertEqual(ids.count, BuiltinTransform.allCases.count, "built-in ids are unique")
    }

    // 14. The built-in path is JSContext-free: every built-in `apply` runs to completion as
    // a pure function with NO TransformEngine and NO JavaScriptCore object constructed (the
    // structural guarantee that the common paste path never touches the sandbox). Cases 1-12
    // already ran these directly; this asserts the whole set applies without an engine.
    func testBuiltinApplyNeverConstructsJSContext() throws {
        // A representative, total (non-throwing) input per built-in; the decoders get inputs
        // they can decode. No engine, no JSContext: just the pure functions.
        let inputs: [BuiltinTransform: String] = [
            .terminalLayout: "First. - One. - Two.",
            .colorFormat: "#0A84FF",
            .trimWhitespace: "a  b",
            .stripRichText: "a",
            .straightQuotes: "\u{201C}a\u{201D}",
            .jsonPretty: "{\"a\":1}",
            .jsonMinify: "{\"a\":1}",
            .base64Encode: "a",
            .base64Decode: "YQ==",
            .urlDecode: "a%20b",
            .fence: "let count = 2", .ansi: "\u{1B}[1mTitle\u{1B}[0m",
            .prompt: "Prompt: Summarize", .context: "Notes", .extract: "~~~\nlet a = 1\n~~~",
            .cleanmd: "## Title", .unwrap: "One\ntwo", .hyphens: "har-\nbor", .bullets: "One\nTwo",
            .quote: "Hello", .linkmd: "https://example.org", .cite: "Draft.pdf",
            .dedupe: "a\na", .sort: "b\na", .csv: "a\tb\n1\t2", .tablemd: "a\tb\n1\t2",
            .cssToken: "#80B", .imageMd: "Poster.png", .fileName: "Folder/Poster.png",
            .duration: "120 seconds", .timecode: "00:02.500",
            .srt: "1\n00:00:02,100 --> 00:00:04,200\nTitle",
            .untimed: "00:02.100 --> 00:04.200\nTitle", .cueList: "00:02.100 --> 00:04.200\nTitle"
        ]
        for builtin in BuiltinTransform.allCases {
            let input = try XCTUnwrap(inputs[builtin], "every built-in needs a sample input")
            XCTAssertNoThrow(try builtin.apply(input), "\(builtin) applies as a pure function")
        }
    }

    func testConfiguredWhitespaceAndIndentation() throws {
        var options = TransformOptions()
        options.collapseWhitespace = false
        let input = "  title  one\t \r\n\t title\t two  "
        XCTAssertEqual(try BuiltinTransform.trimWhitespace.apply(input, options: options), "title  one\ntitle\t two")
        XCTAssertEqual(try BuiltinTransform.trimWhitespace.apply(input), "title one\ntitle two")

        let json = #"{"b":[],"a":{"key":"quoted \" , {} : \\ end"}}"#
        for (indent, unit) in [(JSONIndent.twoSpaces, "  "), (.fourSpaces, "    "), (.tab, "\t")] {
            options.jsonIndent = indent
            let formatted = try BuiltinTransform.jsonPretty.apply(json, options: options)
            XCTAssertTrue(formatted.hasPrefix("{\n\(unit)\"a\": {\n\(unit)\(unit)\"key\": "))
            XCTAssertTrue(formatted.contains("\"b\": []"))
            XCTAssertEqual(try BuiltinTransform.jsonMinify.apply(formatted), try BuiltinTransform.jsonMinify.apply(json))
        }
    }

    func testActivityReferencesKeepPathsOutOfMarkupAndRejectMultilineValues() throws {
        XCTAssertEqual(try BuiltinTransform.fileName.apply("file:///Samples/One%20two.pdf"), "One two.pdf")
        XCTAssertEqual(try BuiltinTransform.fileName.apply(#"Drafts\Week 1\Report.txt"#), "Report.txt")
        XCTAssertEqual(try BuiltinTransform.imageMd.apply("Drafts/Cover [2].jpg"),
                       #"![Cover \[2\]](Cover%20%5B2%5D.jpg)"#)
        XCTAssertEqual(try BuiltinTransform.linkmd.apply("https://example.org/a(b)?v=2"),
                       "[Example](https://example.org/a%28b%29?v=2)")
        XCTAssertThrowsError(try BuiltinTransform.linkmd.apply("file:///Samples/Title.pdf"))
        XCTAssertThrowsError(try BuiltinTransform.cite.apply("https://reader@example.org/"))
        XCTAssertThrowsError(try BuiltinTransform.fileName.apply("Drafts/"))
        XCTAssertThrowsError(try BuiltinTransform.imageMd.apply("one.jpg\ntwo.jpg"))
    }

    func testActivityCleanupPreservesTextOutsideTheRequestedMarkup() throws {
        XCTAssertEqual(try BuiltinTransform.cleanmd.apply("# Heading\nA _word_ and a_b_c"),
                       "Heading\nA word and a_b_c")
        XCTAssertEqual(try BuiltinTransform.hyphens.apply("An inter-\r\n national trip\n-\n42"),
                       "An international trip\n-\n42")
        XCTAssertEqual(try BuiltinTransform.prompt.apply("Prompt: Review\n## Context\nKeep ## Format here"),
                       "## Instructions\nReview\n## Context\nKeep ## Format here")
        XCTAssertEqual(try BuiltinTransform.ansi.apply("\u{1B}[38;5;3mOne\u{1B}[0m\r\nTwo"), "One\r\nTwo")
        XCTAssertThrowsError(try BuiltinTransform.ansi.apply("\u{1B}[2JClear"))
    }

    func testTablesKeepEmptyCellsAndRejectOverBudgetExpansion() throws {
        XCTAssertEqual(try BuiltinTransform.csv.apply("A\tB\tC\r\n\t2\t\r\n"), "A,B,C\n,2,")
        XCTAssertEqual(try BuiltinTransform.dedupe.apply("A\r\nB\r\nA\r\n"), "A\nB\n")
        XCTAssertEqual(try BuiltinTransform.sort.apply("B\nA\n"), "A\nB\n")
        let wide = String(repeating: "x\t", count: 8_000) + "x"
        XCTAssertThrowsError(try BuiltinTransform.tablemd.apply(wide))
    }

    func testTimedTranscriptsAndWebVTTKeepNumericDialogue() throws {
        let transcript = "[00:02.4] First line\n[01:02:03.005] Last line"
        XCTAssertEqual(try BuiltinTransform.untimed.apply(transcript), "First line\nLast line")
        let list = try BuiltinTransform.cueList.apply(transcript)
        XCTAssertEqual(list, "00:02.400  First line\n01:02:03.005  Last line")
        XCTAssertEqual(try BuiltinTransform.untimed.apply(list), "First line\nLast line")
        let srt = "\u{FEFF}1\n00:00:01,000 --> 00:00:02,005\nThree\n42"
        let converted = try BuiltinTransform.srt.apply(srt)
        XCTAssertEqual(try BuiltinTransform.untimed.apply(converted), "Three\n42")
        XCTAssertEqual(try BuiltinTransform.cueList.apply(converted), "00:01.000  Three 42")
        XCTAssertThrowsError(try BuiltinTransform.srt.apply(converted))
        XCTAssertThrowsError(try BuiltinTransform.untimed.apply("42\nplain text"))
    }

    func testTimeConversionsBoundNumericFieldsAndPreserveMilliseconds() throws {
        XCTAssertEqual(try BuiltinTransform.duration.apply("Sample.wav · 8 seconds"), "00:00:08")
        XCTAssertEqual(try BuiltinTransform.duration.apply("02:14.5"), "00:02:14.500")
        XCTAssertEqual(try BuiltinTransform.timecode.apply("First 00:01.000 then 00:08.001"), "1 second")
        XCTAssertEqual(try BuiltinTransform.timecode.apply("00:00:00,005"), "0.005 seconds")
        for invalid in ["-3", "00:70", "1:23:60", String(repeating: "9", count: 100)] {
            XCTAssertThrowsError(try BuiltinTransform.duration.apply(invalid))
        }
    }

    func testUTF8InputAndExpansionLimits() async throws {
        let engine = TransformEngine()
        let input = String(repeating: "é", count: 32_768)
        let identity = try await engine.apply(.builtin(.stripRichText), to: input)
        XCTAssertEqual(identity.utf8.count, 65_536)
        await XCTAssertThrowsErrorAsync(try await engine.apply(.builtin(.stripRichText), to: input + "a"))
        let fits = try await engine.apply(.builtin(.base64Encode), to: String(repeating: "x", count: 49_152))
        XCTAssertEqual(fits.utf8.count, 65_536)
        await XCTAssertThrowsErrorAsync(try await engine.apply(.builtin(.base64Encode), to: String(repeating: "x", count: 49_153)))
    }

    func testStoredDecodingRejectsProtectedOutputAndKeepsOrdinaryConversions() async throws {
        let engine = TransformEngine()
        let encoded = String(repeating: "%61", count: 32)
        let request = PasteRequest(formats: [], plainText: encoded, concealed: false, sourceBundleID: nil)
        await XCTAssertThrowsErrorAsync(try await engine.apply(.builtin(.urlDecode), to: encoded)) { error in
            XCTAssertTrue(error.localizedDescription == "This result cannot be used.")
        }
        await XCTAssertThrowsErrorAsync(try await engine.preparePaste(request, transform: .builtin(.urlDecode)))
        let rejected = await engine.transformedPaste(request, transform: .builtin(.urlDecode))
        XCTAssertTrue(rejected.formats.isEmpty && rejected.plainText == nil)
        let structured = #"{"password": "aaaaaaaaaaaaaaaaaaaa"}"#
        await XCTAssertThrowsErrorAsync(try await engine.apply(.builtin(.jsonMinify), to: structured))
        let protected = String(repeating: "a", count: 32)
        let wrapped = Data(protected.utf8).base64EncodedString()
        await XCTAssertThrowsErrorAsync(try await engine.apply(.builtin(.base64Decode), to: wrapped))
        let plain = "The trail continues beside the lake."
        let controls: [(BuiltinTransform, String, String)] = [
            (.urlDecode, "hello%20world", "hello world"),
            (.base64Encode, plain, Data(plain.utf8).base64EncodedString()),
            (.base64Decode, Data(plain.utf8).base64EncodedString(), plain),
            (.trimWhitespace, "  example@example.invalid  ", "example@example.invalid"),
            (.colorFormat, "#0A84FF", "rgb(10, 132, 255)"),
            (.jsonMinify, #"{"weather": "clear", "distance": 12}"#, #"{"distance":12,"weather":"clear"}"#)
        ]
        for (builtin, input, expected) in controls {
            let value = try await engine.apply(.builtin(builtin), to: input)
            XCTAssertEqual(value, expected)
        }
    }
}
