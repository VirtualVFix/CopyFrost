// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import CopyFrostCore

final class HistoryTextMatchTests: XCTestCase {
    func testPatternDetectionIncludesEscapedWildcards() {
        for query in ["*", "?", #"draft\*"#, #"draft\?"#] {
            XCTAssertTrue(HistoryTextMatch.isPattern(query))
        }
        for query in ["", "text", #"\folder"#, "%_.[+]"] {
            XCTAssertFalse(HistoryTextMatch.isPattern(query))
        }
    }

    func testLiteralSubstringAndWholeFieldAnchors() {
        for value in ["2text", "text1", "Text2", "2 text", "other\ntext"] {
            XCTAssertTrue(HistoryTextMatch.matches(value, query: "TEXT"))
        }
        XCTAssertTrue(HistoryTextMatch.matches("text", query: "TEXT*"))
        XCTAssertTrue(HistoryTextMatch.matches("text\nnext", query: "TE**T*"))
        XCTAssertFalse(HistoryTextMatch.matches("2 text", query: "text*"))
        XCTAssertFalse(HistoryTextMatch.matches("other\ntext", query: "text*"))
        XCTAssertFalse(HistoryTextMatch.matches("text\nnext", query: "*text"))
        XCTAssertTrue(HistoryTextMatch.matches("", query: "*"))
        XCTAssertFalse(HistoryTextMatch.matches("", query: "?"))
        XCTAssertTrue(HistoryTextMatch.matches("anything", query: ""))
    }

    func testEscapesPunctuationAndGraphemeBoundaries() {
        XCTAssertTrue(HistoryTextMatch.matches("a*?", query: #"a\*\?"#))
        XCTAssertFalse(HistoryTextMatch.matches("xa*?", query: #"a\*\?"#))
        XCTAssertTrue(HistoryTextMatch.matches(#"a\b"#, query: #"a\\?"#))
        XCTAssertTrue(HistoryTextMatch.matches("a\\", query: "*\\"))
        XCTAssertTrue(HistoryTextMatch.matches("a.[x]+%_", query: "*.[x]+%_"))
        XCTAssertFalse(HistoryTextMatch.matches("aZx%_", query: "*.[x]+%_"))
        XCTAssertTrue(HistoryTextMatch.matches("cafe\u{301}👩🏽‍💻", query: "CAFÉ?"))
        XCTAssertFalse(HistoryTextMatch.matches("café👩🏽‍💻", query: "café??"))
        XCTAssertTrue(HistoryTextMatch.matches("one\n two", query: "one??two"))
    }

    func testRepeatedInteriorMatchesAndPatternLimit() {
        let body = String(repeating: "a", count: 20_000) + "bcd"
        XCTAssertTrue(HistoryTextMatch.matches(body, query: "*aaaaaaaaaaaaaaaa?b*c*d"))
        XCTAssertFalse(HistoryTextMatch.matches(body, query: "*a*a*a*a*a*a*z*d"))
        XCTAssertFalse(HistoryTextMatch.matches(body, query: String(repeating: "*", count: 4097)))
    }

    func testInteriorQuestionMarkAcrossMachineWordBoundary() {
        let run = String(repeating: "a", count: 64)
        let query = "*" + run + "?b*"
        XCTAssertTrue(HistoryTextMatch.matches("prefix" + run + "雪bsuffix", query: query))
        XCTAssertFalse(HistoryTextMatch.matches("prefix" + run + "bsuffix", query: query))
    }
}
