// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyFrostCore
import SwiftUI
import XCTest
@testable import CopyFrostUI

@MainActor
final class ViewSettingsPreviewTests: XCTestCase {
    func testRichRowsExpandTheLiveExampleInViewSettings() {
        var settings = AppSettings.default
        settings.rowDensity = .compact
        let compact = height(settings)
        XCTAssertGreaterThan(compact, 0)
        settings.rowDensity = .rich
        XCTAssertGreaterThan(height(settings), compact + 20,
                             "The two sample rows should show extra detail at Rich density")
    }

    func testLargerItemTextExpandsTheExistingFontSample() {
        var settings = AppSettings.default
        settings.contentFontSize = AppSettings.contentFontSizeRange.lowerBound
        let small = NSHostingView(rootView: ContentFontControls(settings: .constant(settings)).sample.fixedSize())
        settings.contentFontSize = AppSettings.contentFontSizeRange.upperBound
        let large = NSHostingView(rootView: ContentFontControls(settings: .constant(settings)).sample.fixedSize())
        XCTAssertGreaterThan(small.fittingSize.height, 0)
        XCTAssertGreaterThan(large.fittingSize.height, small.fittingSize.height)
    }

    private func height(_ settings: AppSettings) -> CGFloat {
        let controls = ViewSettingsControls(settings: .constant(settings))
            .frame(width: 600)
            .fixedSize(horizontal: false, vertical: true)
        return NSHostingView(rootView: controls).fittingSize.height
    }
}
#endif
