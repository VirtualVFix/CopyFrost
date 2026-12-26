// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import CryptoKit
import XCTest
@testable import CopyFrostCore

@MainActor
final class DeliveryIntentTests: XCTestCase {
    private let request = PasteRequest(
        formats: [.init(uti: PasteboardUTI.utf8PlainText, data: Data("selection".utf8))],
        plainText: "selection", concealed: false, sourceBundleID: nil
    )

    func testNewerCopyDuringPreparationWins() async {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let coordinator = PasteCoordinator(pasteboard: board)
        let intent = coordinator.beginIntent()
        board.clearContents()
        XCTAssertTrue(board.setString("later copy", forType: .string))
        let count = board.changeCount
        let result = await coordinator.copyToClipboard(request, intent: intent)
        XCTAssertEqual(result, .clipboardChanged)
        XCTAssertEqual(count, board.changeCount)
        XCTAssertEqual(board.string(forType: .string), "later copy")
    }

    func testSelectionCannotInheritANewApplicationTarget() async {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        var events = 0
        let coordinator = PasteCoordinator(pasteboard: board, accessibilityGranted: { true },
            sendKeystroke: { events += 1; return .posted })
        coordinator.target = .init(isFrontmost: { true }, activate: { true })
        let intent = coordinator.beginIntent()
        let count = board.changeCount
        coordinator.target = .init(isFrontmost: { true }, activate: { true })
        let result = await coordinator.paste(request, mode: .fullFormats, autoPasteEnabled: true, intent: intent)
        XCTAssertEqual(result, .cancelled)
        XCTAssertEqual(events, 0)
        XCTAssertEqual(count, board.changeCount)
    }

    func testRevocationDuringRegistrationCancelsPublicationAndBalancesPoller() async throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let revision = HistoryRevision(queue: store.dbQueue)
        let item = ClipItem(contentRefs: [], primaryType: .text, byteSize: 0,
                            contentHash: Data([0]), encryption: EncryptionMetadata(keyID: crypto.keyID))
        try await store.insert(item)
        let count = revision.current
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let previous = board.changeCount
        var aborted = 0
        let coordinator = PasteCoordinator(pasteboard: board,
            onBeforePasteboardWrite: { _ = try? await store.reclassifyAsCredential(id: item.id) },
            onPasteboardWriteAborted: { aborted += 1 })
        let result = await coordinator.copyToClipboard(request, isCurrent: { count == revision.current })
        XCTAssertNotEqual(count, revision.current)
        XCTAssertEqual(result, .cancelled)
        XCTAssertEqual(board.changeCount, previous)
        XCTAssertEqual(aborted, 1)
    }
}
