// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import CryptoKit
import XCTest
@testable import CopyNestCore
@testable import CopyNestUI

@MainActor
final class HistoryExportPresentationTests: XCTestCase {
    func testCancelInvalidatesQueuedPresentationBeforeAnyGrantOrPanel() async throws {
        let key = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: key)
        let query = HistoryQuery(dbQueue: store.dbQueue, crypto: key)
        let row = HistoryRow(
            id: UUID(), primaryType: .credential, sourceBundleID: nil, sourceAppName: nil,
            capturedAt: Date(), expiresAt: nil, pinned: false, redacted: true,
            byteSize: 0, preview: "", labels: [], hasPlainText: true, revision: UUID()
        )
        let access = HistoryExportAccess(
            ifCurrent: { XCTFail("Cancelled work must not start"); return false },
            isCurrent: { _, _ in false },
            authorizeReveal: { _, _ in XCTFail("Unexpected reveal"); return false },
            isRevealed: { _, _ in false },
            willCommit: { _ in XCTFail("Unexpected write"); return false }
        )
        let presenter = HistoryExportPanel()
        var results: [Bool] = []
        presenter.present(row: row, query: query, defaultFolder: nil, textFormat: .matchContent,
                          access: access, locateOriginal: { _, _ in XCTFail("Unexpected recovery") },
                          completion: { results.append($0) })
        XCTAssertTrue(presenter.isPresenting)
        presenter.cancel()
        presenter.cancel()
        await Task.yield()
        XCTAssertFalse(presenter.isPresenting)
        XCTAssertEqual(results, [false])
    }

    func testKeepBothNumbersOnlyTheBaseAndFormatChangesPreserveDotsInTheName() {
        let base = HistoryExportOptions.removingSuffix("png", from: "Project.v2.PNG")
        XCTAssertEqual(base, "Project.v2")
        XCTAssertEqual(HistoryExportPanel.nextBase(base), "Project.v2 2")
        XCTAssertEqual(HistoryExportPanel.nextBase("Project.v2 2"), "Project.v2 3")
        XCTAssertEqual(HistoryExportOptions.removingSuffix("png", from: "Project.v2"), "Project.v2")
    }

    func testDestinationFailuresGiveSpecificEnglishRecoveryWithoutPaths() {
        XCTAssertEqual(HistoryExportPanel.message(for: .sourceDestination),
                       "Choose a different name or location to protect the original.")
        XCTAssertEqual(HistoryExportPanel.message(for: .destinationUnavailable),
                       "Choose a writable folder or restore access to this destination.")
        XCTAssertEqual(HistoryExportPanel.message(for: .insufficientSpace),
                       "There isn’t enough space. Choose another destination or free some space.")
    }
}
#endif
