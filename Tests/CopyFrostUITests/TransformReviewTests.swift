// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import CopyFrostCore
@testable import CopyFrostUI

final class TransformReviewTests: XCTestCase {
    private func comparison(_ original: String, _ output: String,
                            options: TransformOptions = .init(),
                            transform: Transform = .builtin(.terminalLayout)) -> TransformReview? {
        TransformReview(original: original, output: output, transform: transform, options: options)
    }

    func testUnchangedAndEmptyResultsCannotBeConfirmed() {
        XCTAssertNil(comparison("same", "same"))
        XCTAssertNil(comparison("original", ""))
        XCTAssertNotNil(comparison("original", "result"))
    }

    func testReplacementReviewBindsExactBytesChoiceAndOptions() throws {
        let start = try XCTUnwrap(comparison("café", "one"))
        XCTAssertEqual(comparison("café", "one"), start)
        XCTAssertNotEqual(comparison("cafe\u{301}", "one"), start)
        XCTAssertNotEqual(comparison("café", "two"), start)
        XCTAssertNotEqual(comparison("café", "one", transform: .builtin(.trimWhitespace)), start)
        var options = TransformOptions()
        options.terminalWidth = .columns(12)
        XCTAssertNotEqual(comparison("café", "one", options: options), start)
    }
}
