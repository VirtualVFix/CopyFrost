// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

final class ClassifierTextSyntaxTests: XCTestCase {
    func testCodeAndDataSamplesAreDistinct() {
        let cases: [(String, TextSyntax, PrimaryType)] = [
            ("import Foundation\nstruct Note {\n let count: Int\n}", .swift, .code),
            ("func total() -> Int { 42 }", .swift, .code),
            ("def total(lines):\n    return len(lines)", .python, .code),
            ("<article><p>sample</p></article>", .html, .code),
            ("<script>unused()</script>", .html, .code),
            (" {\"points\": [1, 2]} \n", .json, .data),
            ("[true, null, false]", .json, .data),
            ("name: demo\n# options\nitems:\n  - one\n  - two", .yaml, .data),
            ("<?xml version=\"1.0\"?>\n<list><item/></list>", .xml, .data)
        ]
        for (text, syntax, primary) in cases {
            XCTAssertEqual(TextSyntax.detect(text), syntax)
            XCTAssertEqual(syntax.primaryType, primary)
        }
    }

    func testProseMalformedAndOversizedInputsStayUnclassified() {
        for text in ["", "false", "A note: later", "Reminder: later", "1. next step", "[] trailing",
                     "a < b > c", "<tag>unfinished", "<start></end>", "swift build", "let us continue",
                     "the first line\nsummary: done", "https://example.invalid", "{broken}",
                     "<!DOCTYPE record SYSTEM 'about:blank'><record/>",
                     "let value = " + String(repeating: "1", count: Classifier.analysisByteLimit)] {
            XCTAssertNil(TextSyntax.detect(text))
        }
    }
}
