// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import XCTest
@testable import CopyNestUI

@MainActor
final class LayoutSurfacesTests: XCTestCase {
    private func aboutSize(version: String, scheme: ColorScheme) -> CGSize {
        let view = AboutView(versionLine: version, onWebsite: {}, onSource: {}, onLicense: {},
                             onWhatsNew: {}, onAcknowledgements: {})
        return NSHostingView(rootView: view.environment(\.colorScheme, scheme)).fittingSize
    }

    func testAboutFitsGalleryContentBelowNativeTitleBar() {
        let version = AboutCopy.versionLine(short: "0.1.0", build: "1")
        for scheme in [ColorScheme.light, .dark] {
            let size = aboutSize(version: version, scheme: scheme)
            XCTAssertEqual(size.width, 380)
            // The 482-point gallery includes 40 points of window chrome.
            XCTAssertEqual(size.height, 442, accuracy: 1)
        }
    }

    func testAboutGrowsVerticallyForWrappedVersion() {
        let standard = aboutSize(version: "Version 1", scheme: .light)
        let long = aboutSize(version: "Version " + String(repeating: "development build ", count: 10),
                             scheme: .light)
        XCTAssertEqual(long.width, standard.width)
        XCTAssertGreaterThan(long.height, standard.height)
    }

    func testStripOverflowKeepsViewportAndPageOverlapOnBothAxes() {
        XCTAssertEqual(QuickStripView.cellCount, 9)
        XCTAssertEqual(QuickStripView.size(rows: 1), CGSize(width: 1010, height: 174))
        XCTAssertEqual(QuickStripView.size(rows: 2), CGSize(width: 1010, height: 322))
        let viewport = CGRect(x: 0, y: 0, width: 982, height: 264)
        for horizontal in [true, false] {
            let fits = StripEdges(visible: viewport, content: viewport.size, horizontal: horizontal)
            XCTAssertFalse(fits.before || fits.after)
            let overflow = StripEdges(visible: viewport, content: CGSize(width: 2200, height: 640),
                                      horizontal: horizontal)
            XCTAssertFalse(overflow.before)
            XCTAssertTrue(overflow.after)
            XCTAssertEqual(overflow.page(before: false), horizontal ? 982 - 36 : 264 - 27)
            XCTAssertEqual(overflow.page(before: true), 0)
        }
    }
}
#endif
