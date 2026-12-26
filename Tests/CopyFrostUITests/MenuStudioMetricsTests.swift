// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import XCTest
import SwiftUI
@testable import CopyFrostCore
@testable import CopyFrostUI

/// Window heights of the status menu, measured from the studio at its 380 point width.
@MainActor
final class MenuStudioMetricsTests: XCTestCase {
    private func rows(_ count: Int = 5) -> [HistoryRow] {
        (0..<count).map { index in
            HistoryRow(id: UUID(), primaryType: .text, sourceBundleID: nil, sourceAppName: "Notes",
                       capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
                       byteSize: 0, preview: "Synthetic row \(index)", labels: [], quickNumber: index + 1,
                       revision: UUID())
        }
    }

    private func height(_ model: MenuBarPopoverModel) -> CGFloat {
        NSHostingView(rootView: MenuBarPopoverContent(model: model, onAction: { _ in })).fittingSize.height
    }

    func testMenuWithoutAlertsMatchesTheStudio() {
        XCTAssertEqual(height(MenuBarPopoverModel(recentClips: rows())), 563, accuracy: 1)
        XCTAssertEqual(height(MenuBarPopoverModel(recentClips: [])), 328, accuracy: 1)
        XCTAssertEqual(height(MenuBarPopoverModel(recentClips: rows(), maskRecords: false)), 616, accuracy: 1)
    }

    func testEachAlertAddsItsStudioHeight() {
        XCTAssertEqual(height(MenuBarPopoverModel(recentClips: rows(), paused: true)), 621, accuracy: 1)
        XCTAssertEqual(height(MenuBarPopoverModel(recentClips: rows(), historyFull: true)), 636.5, accuracy: 1)
        XCTAssertEqual(height(MenuBarPopoverModel(recentClips: rows(), setupReminder: .skipped)), 653,
                       accuracy: 1)
        XCTAssertEqual(height(MenuBarPopoverModel(recentClips: [], setupReminder: .unfinished,
                                                  awaitingSetup: true)), 386, accuracy: 1)
        XCTAssertEqual(height(MenuBarPopoverModel(recentClips: rows(), isRecordingDetected: true)),
                       617.5, accuracy: 1.5)
    }

    func testLockedMenusEndUnderQuit() {
        XCTAssertEqual(height(MenuBarPopoverModel(recentClips: [], isLocked: true)), 278, accuracy: 1)
        XCTAssertEqual(height(MenuBarPopoverModel(recentClips: [], isLocked: true, menuOnlyLock: true)),
                       293.5, accuracy: 1.5)
    }

    func testMenuAlertSummaryTakesOneLine() {
        let entries = [
            UserNotice.captureFailed(reason: .storeWrite),
            .watchedFolderAccessLost(folderID: UUID(), folderDisplayName: "Example screenshots"),
            .oversizedImage(limitBytes: 10_000_000)
        ].map { NoticeEntry(notice: $0) }
        let block = NoticeSummary(entries: entries, concealed: false, boxed: true, onAction: { _, _ in })
            .frame(width: 364)
        XCTAssertEqual(NSHostingView(rootView: block).fittingSize.height, 51, accuracy: 2)
    }
}
#endif
