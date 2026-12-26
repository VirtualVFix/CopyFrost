// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import CopyFrostCore
import XCTest
@testable import CopyFrostUI

final class MegabyteDraftTests: XCTestCase {
    private let megabyte = 1_048_576

    func testLimitsMatchTheStoredBudgets() {
        XCTAssertEqual(AppSettings.bytesPerMegabyte, megabyte)
        XCTAssertEqual(AppSettings.maximumImageBytes, 50 * megabyte)
        XCTAssertEqual(AppSettings.maximumTextBytes, 16 * megabyte)
        XCTAssertEqual(MegabyteDraft(saved: megabyte, maximum: 16).note, "1–16 MB")
    }

    func testSavedSizeShowsAsValidTextWithItsRange() {
        var draft = MegabyteDraft(saved: 10 * megabyte, maximum: 50)
        XCTAssertEqual(draft.text, "10")
        XCTAssertTrue(draft.isValid)
        XCTAssertEqual(draft.note, "1–50 MB")
        XCTAssertEqual(draft.saved, 10 * megabyte)
        XCTAssertNil(draft.commit())
    }

    func testOnlyWholeASCIINumbersInRangeAreAccepted() {
        for text in ["", "0", "51", "1.5", "+5", "-5", " 5", "abc", "\u{0665}"] {
            var draft = MegabyteDraft(saved: 10 * megabyte, maximum: 50)
            draft.text = text
            XCTAssertFalse(draft.isValid, text)
            XCTAssertEqual(draft.note, "Enter a whole number from 1 to 50 MB.", text)
            XCTAssertNil(draft.commit(), text)
            XCTAssertEqual(draft.text, text)
            XCTAssertEqual(draft.saved, 10 * megabyte, text)
        }
    }

    func testValidEditCommitsOnceAndNormalizes() {
        for (text, megabytes) in [("1", 1), ("50", 50), ("013", 13)] {
            var draft = MegabyteDraft(saved: 10 * megabyte, maximum: 50)
            draft.text = text
            XCTAssertEqual(draft.commit(), megabytes * megabyte, text)
            XCTAssertEqual(draft.saved, megabytes * megabyte, text)
            XCTAssertEqual(draft.text, String(megabytes), text)
            XCTAssertNil(draft.commit(), text)
        }
        var same = MegabyteDraft(saved: 10 * megabyte, maximum: 50)
        same.text = "010"
        XCTAssertNil(same.commit())
        XCTAssertEqual(same.text, "10")
    }

    func testSizeThatIsNotAWholeMegabyteIsKeptUntilEdited() {
        var draft = MegabyteDraft(saved: 5_000_000, maximum: 50)
        XCTAssertEqual(draft.text, "4.77")
        XCTAssertTrue(draft.isValid)
        XCTAssertNil(draft.commit())
        XCTAssertEqual(draft.saved, 5_000_000)
        draft.text = "5"
        XCTAssertEqual(draft.commit(), 5 * megabyte)
        XCTAssertEqual(draft.saved, 5 * megabyte)
    }

    func testRestoreAndRefreshReplaceTheTypedText() {
        var draft = MegabyteDraft(saved: 10 * megabyte, maximum: 50)
        draft.text = "99"
        draft.restore()
        XCTAssertEqual(draft.text, "10")
        draft.text = "99"
        draft.refresh(saved: 3 * megabyte)
        XCTAssertEqual(draft.text, "3")
        XCTAssertEqual(draft.saved, 3 * megabyte)
        XCTAssertTrue(draft.isValid)
    }
}
#endif
