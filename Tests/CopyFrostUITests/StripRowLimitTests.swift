// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import CryptoKit
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class StripRowLimitTests: XCTestCase {
    private func makeModel(limit: Int, count: Int) throws -> HistoryPanelViewModel {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        var settings = AppSettings.default
        settings.quickStripMode = true
        settings.quickStripRows = limit
        let model = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto),
                                          settings: settings)
        model.requestOpen()
        model.rows = (0..<count).map { _ in
            HistoryRow(id: UUID(), primaryType: .text, sourceBundleID: nil, sourceAppName: nil,
                       capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
                       byteSize: 4, preview: "Test", labels: [])
        }
        return model
    }

    private func measuredHeight(limit: Int, count: Int, width: CGFloat = 984) throws -> CGFloat {
        let model = try makeModel(limit: limit, count: count)
        let host = NSHostingController(rootView: QuickStripView(viewModel: model))
        return host.sizeThatFits(in: CGSize(width: width, height: 700)).height
    }

    func testFourRowLimitUsesOccupiedRowsAndReservesPeekOnlyForOverflow() throws {
        XCTAssertEqual(try measuredHeight(limit: 4, count: 54), 564)
        XCTAssertEqual(try measuredHeight(limit: 4, count: 0), 174)
        XCTAssertEqual(try measuredHeight(limit: 4, count: 1), 174)
        XCTAssertEqual(try measuredHeight(limit: 4, count: 9), 174)
        XCTAssertEqual(try measuredHeight(limit: 4, count: 10), 295)
        XCTAssertEqual(try measuredHeight(limit: 4, count: 19), 416)
        XCTAssertEqual(try measuredHeight(limit: 4, count: 36), 537)
        XCTAssertEqual(try measuredHeight(limit: 4, count: 37), 564)
    }

    func testColumnBoundaryIncludesBothMarginsAndOnlyInteriorGaps() throws {
        XCTAssertEqual(try measuredHeight(limit: 2, count: 9, width: 984), 174)
        XCTAssertEqual(try measuredHeight(limit: 2, count: 9, width: 983), 295)
        XCTAssertEqual(try measuredHeight(limit: 2, count: 16, width: 983), 295)
        XCTAssertEqual(try measuredHeight(limit: 2, count: 17, width: 983), 322)
        XCTAssertEqual(try measuredHeight(limit: 1, count: 54, width: 800), 174)
    }
}

extension StripRowLimitTests {
    private func settleLayout() async {
        await withCheckedContinuation { continuation in
            RunLoop.main.perform { continuation.resume() }
        }
    }

    func testPanelFollowsLoadsDeletionAndLimitChangesWithoutMovingTopEdge() async throws {
        let model = try makeModel(limit: 4, count: 19)
        let items = model.rows
        model.rows = []
        let panel = PanelWindow(rootView: QuickStripView(viewModel: model))
        let observer = panel.observeLayout(of: model)
        defer {
            observer.cancel()
            panel.close()
        }
        XCTAssertFalse(panel.styleMask.contains(.resizable))
        XCTAssertEqual(panel.frame.height, 174)
        let columns = max(1, Int((panel.frame.width - 28 + 7) / 107))
        model.rows = Array(items.prefix(columns * 2 + 1))
        await settleLayout()
        XCTAssertEqual(panel.frame.height, 416)
        let top = panel.frame.maxY
        model.settings.quickStripRows = 2
        await settleLayout()
        XCTAssertEqual(panel.frame.height, 322)
        model.rows.removeLast()
        await settleLayout()
        XCTAssertEqual(panel.frame.height, 295)
        model.rows.removeLast(columns)
        await settleLayout()
        XCTAssertEqual(panel.frame.height, 174)
        XCTAssertEqual(panel.frame.maxY, top)
        XCTAssertEqual(model.settings.quickStripRows, 2)

        model.settings.quickStripRows = 1
        model.rows = items
        await settleLayout()
        XCTAssertEqual(panel.frame.height, 174)
        XCTAssertEqual(model.stripRows.count, items.count)
        model.expandToFull()
        await settleLayout()
        XCTAssertTrue(panel.styleMask.contains(.resizable))
    }

    func testQueuedUpdatesRespectHideReopenAndManualHistorySize() async throws {
        let model = try makeModel(limit: 2, count: 22)
        let panel = PanelWindow(rootView: Color.clear)
        let observer = panel.observeLayout(of: model)
        defer {
            observer.cancel()
            panel.close()
        }
        XCTAssertEqual(panel.frame.height, 322)
        let items = model.rows
        model.rows.removeAll()
        model.panelDidHide()
        await settleLayout()
        XCTAssertEqual(panel.frame.height, 322)
        model.requestOpen()
        panel.configure(for: model)
        XCTAssertEqual(panel.frame.height, 174)
        model.rows = items
        await settleLayout()
        XCTAssertEqual(panel.frame.height, 322)

        model.settings.quickStripRows = 4
        model.expandToFull()
        panel.configure(for: model)
        XCTAssertTrue(panel.styleMask.contains(.resizable))
        panel.setContentSize(CGSize(width: 710, height: 510), anchoredTopLeft: true)
        let manualFrame = panel.frame
        model.rows.removeAll()
        await settleLayout()
        XCTAssertEqual(panel.frame, manualFrame)
    }

    func testScreenClampRecalculatesColumnsAndRecovers() {
        let layout = StripLayout(limit: 4, itemCount: 18)
        XCTAssertEqual(layout.size(fitting: CGSize(width: 800, height: 700)), CGSize(width: 800, height: 416))
        XCTAssertEqual(layout.size(fitting: CGSize(width: 800, height: 380)), CGSize(width: 800, height: 380))
        XCTAssertEqual(layout.size(fitting: CGSize(width: 1440, height: 800)), CGSize(width: 984, height: 295))
    }
}
#endif
