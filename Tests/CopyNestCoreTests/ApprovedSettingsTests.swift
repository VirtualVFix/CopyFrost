// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyNestCore

final class ApprovedSettingsTests: XCTestCase {
    func testFreshDefaultsAndIndependentMenuLimit() throws {
        let fresh = AppSettings.default
        XCTAssertEqual(fresh.menuRecentItemCount, 5)
        XCTAssertTrue(fresh.requireTouchIDForCredentials)
        XCTAssertFalse(fresh.screenshotAutoCaptureEnabled)
        XCTAssertEqual(fresh.maxItems, 15)
        XCTAssertEqual(fresh.idleLockSeconds, 0)
        XCTAssertEqual(fresh.categoryTTLs[.credential]?.ttl(), 600)
        XCTAssertFalse(fresh.maskWhileRecording)
        XCTAssertEqual(AppSettings.maxItemsRange, 5...5_000)
        XCTAssertEqual(AppSettings.maxItemsStep, 1)
        XCTAssertEqual(AppSettings.menuRecentItemRange, 0...15)
    }

    func testNumericRangeAndClampingDoNotRewriteExistingHistoryChoices() throws {
        for value in [5, 9, 10, 15, 25, 256, 257, 2048, 5000] {
            let json = #"{"maxItems":\#(value),"menuRecentItemCount":25,"idleLockSeconds":300,"maskWhileRecording":true}"#
            let saved = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
            XCTAssertEqual(saved.maxItems, value)
            XCTAssertEqual(saved.menuRecentItemCount, 15)
            XCTAssertEqual(saved.idleLockSeconds, 300)
            XCTAssertTrue(saved.maskWhileRecording)
            XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(saved)), saved)
        }
    }

    func testVisiblePopoverNeverFetchesMoreThanFifteen() {
        for (requested, expected) in [(0, 0), (5, 5), (15, 15), (16, 15), (5000, 15)] {
            XCTAssertEqual(PopoverLockPolicy.recentFetchLimit(isLocked: false, popoverVisible: true,
                                                             configured: requested), expected)
            XCTAssertEqual(PopoverLockPolicy.recentFetchLimit(isLocked: true, popoverVisible: true,
                                                             configured: requested), 0)
        }
    }
}
