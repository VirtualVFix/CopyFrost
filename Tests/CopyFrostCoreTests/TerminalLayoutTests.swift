// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

final class TerminalLayoutTests: XCTestCase {
    private let terminal = "com.apple.Terminal"

    func testListBoundariesContinuationAndUnbrokenLink() throws {
        let link = "https://example.invalid/path?query=one"
        let text = "Overview: 1. Alpha beta. 2. See \(link) now."
        let result = try TerminalLayout.restore(text, width: .columns(11))
        XCTAssertEqual(result, "Overview:\n\n1. Alpha\n   beta.\n\n2. See\n   \(link)\n   now.")
        let paragraphs = try TerminalLayout.restore(text, width: .keepParagraphs)
        XCTAssertEqual(paragraphs, "Overview:\n\n1. Alpha beta.\n\n2. See \(link) now.")
    }

    func testAutomaticRestorationRequiresOptInAndEligibleSourceAndEnabledBuiltin() {
        var config = TransformConfig()
        config.options.terminalWidth = .columns(8)
        let text = "Sample output from Terminal."
        XCTAssertNil(config.restoredTerminalText(text, sourceBundleID: terminal))
        config.restoreTerminalOnCopy = true
        XCTAssertNil(config.restoredTerminalText(text, sourceBundleID: nil))
        XCTAssertNil(config.restoredTerminalText(text, sourceBundleID: terminal + ".other"))
        XCTAssertNil(config.restoredTerminalText("Short.", sourceBundleID: terminal))
        XCTAssertEqual(config.restoredTerminalText(text, sourceBundleID: terminal), "Sample\noutput\nfrom\nTerminal.")
        config.setEnabled(false, for: BuiltinTransform.terminalLayout.id)
        XCTAssertNil(config.restoredTerminalText(text, sourceBundleID: terminal))
    }

    func testCommandsAndStructuredTextStayByteIdentical() throws {
        var config = TransformConfig()
        config.restoreTerminalOnCopy = true
        config.options.terminalWidth = .columns(4)
        for text in ["$ echo one two three", "git status --short", "let value = 123",
                     "func sample() {\r\n    return\r\n}", "{\"text\": \"word word\"}",
                     "name\tvalue\tvalue", "Overview:\n    keep indentation", "echo one | cat"] {
            XCTAssertNil(config.restoredTerminalText(text, sourceBundleID: terminal))
            let output = try BuiltinTransform.terminalLayout.apply(text, options: config.options)
            XCTAssertTrue(text.utf8.elementsEqual(output.utf8))
        }
    }

    func testCustomWidthPreservesLongWordsAndNeverWritesDefault() throws {
        let config = TransformConfig()
        var options = config.options
        options.terminalWidth = .columns(1)
        let output = try BuiltinTransform.terminalLayout.apply("\u{1B}[31mAlpha\u{1B}[0m βeta\r\n\r\nNext", options: options)
        XCTAssertEqual(output, "Alpha\nβeta\n\nNext")
        XCTAssertEqual(config.options.terminalWidth, .columns(80))
        options.terminalWidth = .columns(0)
        XCTAssertThrowsError(try BuiltinTransform.terminalLayout.apply("Sample", options: options))
        XCTAssertThrowsError(try TerminalLayout.restore("Sample", width: .columns(-1)))
    }

    func testAutomaticLayoutRequiresProseRatherThanJustANarrowWidth() throws {
        var config = TransformConfig()
        config.restoreTerminalOnCopy = true
        config.options.terminalWidth = .columns(8)
        for input in ["which python3", "toolname list installed packages", "whereis swift",
                      "customtool build release artifacts", "customtool copy output.txt",
                      "Sample output from Terminal.\nwhich python3", "one two three four five",
                      "https://example.invalid/a-long-path", "which python3\r\n"] {
            XCTAssertNil(config.restoredTerminalText(input, sourceBundleID: terminal))
        }
        XCTAssertEqual(try BuiltinTransform.terminalLayout.apply("which python3", options: config.options),
                       "which python3")
        XCTAssertEqual(try BuiltinTransform.terminalLayout.apply("one two three", options: config.options),
                       "one two\nthree")
    }

    func testQuotedArgumentsAreNotReflowedOnCapture() throws {
        var config = TransformConfig()
        config.restoreTerminalOnCopy = true
        config.options.terminalWidth = .columns(8)
        for example in [#"say "Tasks: 1. Read 2. Write""#, "example 'Tasks: 1. Read 2. Write'",
                        "say $'Tasks: 1. Read 2. Write'", "custom_tool Tasks: 1. Read 2. Write",
                        "say prefix'Tasks: 1. Read 2. Write'"] {
            XCTAssertNil(config.restoredTerminalText(example, sourceBundleID: terminal))
        }
        XCTAssertNotNil(config.restoredTerminalText("Tasks: 1. Read 2. Write", sourceBundleID: terminal))
    }

    func testAutomaticFlattenedListsAndSentencesPreserveWholeWebLinks() throws {
        var config = TransformConfig()
        config.restoreTerminalOnCopy = true
        config.options.terminalWidth = .columns(8)
        let link = "https://example.invalid/long-path?q=one&view=notes"
        let input = "Next steps: 1. Read the guide. 2. Visit \(link) for details."
        let formatted = try XCTUnwrap(config.restoredTerminalText(input, sourceBundleID: terminal))
        XCTAssertTrue(formatted.contains("\n\n1. Read"))
        XCTAssertTrue(formatted.contains("\n\n2. Visit"))
        XCTAssertTrue(formatted.contains("\n   \(link)\n"))
        XCTAssertEqual(formatted.components(separatedBy: link).count, 2)
        let sentence = "The morning trail is open. Follow the markers."
        XCTAssertNotNil(config.restoredTerminalText(sentence, sourceBundleID: terminal))
        config.options.terminalWidth = .keepParagraphs
        XCTAssertTrue(try XCTUnwrap(config.restoredTerminalText(input, sourceBundleID: terminal)).contains(link))
    }
}
