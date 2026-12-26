// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import XCTest
@testable import CopyFrostUI

@MainActor
final class NoticePresentationTests: XCTestCase {
    func testBannerOpensOneCardAndRecordsOneOpenPerPresentation() {
        var showing = false
        var opens = 0
        NoticeBanner.openDetails(isPresented: &showing) { opens += 1 }
        XCTAssertTrue(showing)
        NoticeBanner.openDetails(isPresented: &showing) { opens += 1 }
        XCTAssertEqual(opens, 1)

        showing = false
        NoticeBanner.openDetails(isPresented: &showing) { opens += 1 }
        XCTAssertTrue(showing)
        XCTAssertEqual(opens, 2)
    }

    func testStandaloneBannerPresentsWithoutLoggingCallback() {
        var showing = false
        NoticeBanner.openDetails(isPresented: &showing, onOpen: nil)
        XCTAssertTrue(showing)
    }
}
#endif
