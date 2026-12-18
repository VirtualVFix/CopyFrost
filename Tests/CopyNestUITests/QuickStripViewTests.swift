// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import CryptoKit
import SwiftUI
import XCTest
@testable import CopyNestCore
@testable import CopyNestUI

@MainActor
final class QuickStripViewTests: XCTestCase {
    func testPanelUsesVisibleWidthAndRecoversOnLargerDisplay() {
        let small = CGRect(x: -1024, y: 30, width: 970, height: 720)
        let large = CGRect(x: 0, y: 24, width: 1440, height: 850)
        let strip = QuickStripView.stripSize
        XCTAssertEqual(PanelWindow.fittedSize(strip, visibleFrame: small).width, small.width)
        XCTAssertEqual(PanelWindow.fittedSize(strip, visibleFrame: large), strip)
        XCTAssertEqual(PanelWindow.fittedSize(QuickStripView.fullSize, visibleFrame: small), QuickStripView.fullSize)
    }

    func testStripFitsNarrowWidthProposals() throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let vm = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto))
        vm.displayMode = .strip
        let preview = String(repeating: "long preview ", count: 20)
        vm.rows = (0..<QuickStripView.cellCount).map { _ in
            HistoryRow(
                id: UUID(), primaryType: .text, sourceBundleID: nil, sourceAppName: nil,
                capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
                byteSize: preview.utf8.count, preview: preview, labels: []
            )
        }

        let host = NSHostingController(rootView: QuickStripView(viewModel: vm))
        let wide = host.sizeThatFits(in: QuickStripView.stripSize)
        XCTAssertGreaterThan(wide.width, 0)
        for width in [CGFloat(1024), 800] {
            let size = host.sizeThatFits(in: CGSize(width: width, height: wide.height))
            XCTAssertGreaterThan(size.width, 0)
            XCTAssertLessThanOrEqual(size.width, width)
            XCTAssertEqual(size.height, wide.height)
        }
    }
}
#endif
