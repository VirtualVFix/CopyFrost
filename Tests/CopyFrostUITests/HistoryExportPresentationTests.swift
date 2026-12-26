// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import CryptoKit
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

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
        var results: [URL?] = []
        presenter.present(row: row, query: query, defaultFolder: nil, textFormat: .matchContent,
                          access: access, locateOriginal: { _, _ in XCTFail("Unexpected recovery") },
                          openSettings: { XCTFail("Cancelled work must not open Settings") },
                          completion: { results.append($0) })
        XCTAssertTrue(presenter.isPresenting)
        presenter.cancel()
        presenter.cancel()
        await Task.yield()
        XCTAssertFalse(presenter.isPresenting)
        XCTAssertEqual(results, [nil], "nothing was written")
    }

    func testKeepBothNumbersOnlyTheBaseAndFormatChangesPreserveDotsInTheName() {
        let base = HistoryExportOptions.removingSuffix("png", from: "Project.v2.PNG")
        XCTAssertEqual(base, "Project.v2")
        XCTAssertEqual(HistoryExportPanel.nextBase(base), "Project.v2 2")
        XCTAssertEqual(HistoryExportPanel.nextBase("Project.v2 2"), "Project.v2 3")
        XCTAssertEqual(HistoryExportOptions.removingSuffix("png", from: "Project.v2"), "Project.v2")
    }

    func testTheNoteUnderTheFormatMatchesTheStudiosBoxForEachKind() {
        func note(video: Bool = false, protected: Bool = false, personal: Bool = false, file: Bool = false,
                  caption: Bool = false) -> ExportNote {
            ExportNote(isVideoFrame: video, isProtected: protected, isPersonal: personal, isFile: file,
                       hasCaption: caption)
        }
        XCTAssertEqual(note().title, "Independent copy")
        XCTAssertEqual(note().detail, "The History item, its position and its expiration stay unchanged.")
        XCTAssertFalse(note().caution)
        for (sensitive, title) in [(note(protected: true, file: true), "Protected item"),
                                   (note(personal: true), "Contains personal details")] {
            XCTAssertEqual(sensitive.title, title)
            XCTAssertEqual(sensitive.detail,
                           "Anyone with access to the saved file can read it. Expiration in CopyFrost will leave the file in place.")
            XCTAssertTrue(sensitive.caution)
        }
        XCTAssertEqual(note(file: true).title, "Save a copy of the file")
        XCTAssertEqual(note(caption: true).title, "Two representations")
        XCTAssertEqual(note(video: true, protected: true).title, "Video frame")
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
