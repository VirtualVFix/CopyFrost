// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
import CopyNestCore
@testable import CopyNestUI

@MainActor
final class WhatsNewWindowTests: XCTestCase {
    func testFactoryLeavesReusableWindowClosedForExactFallbackAndEmptyNotes() {
        let notes = ReleaseNotes(versions: [
            "1.0": .init(features: Array(repeating: "A long release note", count: 40), fixes: [])
        ])
        let cases: [(String?, ReleaseNotes)] = [("1.0", notes), (nil, notes), ("2.0", .init(versions: [:]))]
        for (version, bundle) in cases {
            let window = WhatsNewView.makeWindow(
                currentVersion: version, notes: bundle, suppressAutoPopup: .constant(true)
            )
            XCTAssertFalse(window.isVisible)
            XCTAssertTrue(window.styleMask.contains(.closable))
            XCTAssertFalse(window.isReleasedWhenClosed)
            let size = WhatsNewView.contentSize(availableHeight: NSScreen.main?.visibleFrame.height ?? 700,
                                               hasNotes: !bundle.versions.isEmpty)
            XCTAssertEqual(window.contentView?.bounds.size, size)
            XCTAssertEqual(size.width, 470)
            XCTAssertLessThanOrEqual(size.height, 622)
            XCTAssertEqual(window.sharingType, ScreenCaptureExclusion.sharingType)
            window.close()
        }
    }
}
#endif
