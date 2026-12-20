// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import XCTest
import CryptoKit
@testable import CopyNestCore
@testable import CopyNestUI

@MainActor
final class MorePlacementTests: XCTestCase {
    private func pane(_ row: HistoryRow, peek: Bool = false, masked: Bool = false) throws -> DetailPaneView {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        var settings = AppSettings.default
        settings.previewPaneEnabled = !peek
        settings.peekOnClick = peek
        let vm = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto), settings: settings)
        vm.isMaskedForRecording = masked
        vm.rows = [row]
        vm.select(row.id)
        if peek { vm.togglePeek() }
        let controller = PreviewController()
        controller.bind(to: vm)
        return DetailPaneView(detail: nil, row: row, isMaskedForRecording: masked, fixedPaneWidth: false,
                              viewModel: vm, controller: controller)
    }

    private func height(_ pane: DetailPaneView, width: CGFloat) -> CGFloat {
        NSHostingView(rootView: pane.frame(width: width).fixedSize(horizontal: false, vertical: true)).fittingSize.height
    }

    func testOnlyPeekWrapsMoreBesideDeliveryButtons() throws {
        let row = HistoryRow(id: UUID(), primaryType: .text, sourceBundleID: nil, sourceAppName: nil,
                             capturedAt: .distantPast, expiresAt: nil, pinned: false, redacted: false,
                             byteSize: 0, preview: "", labels: [], hasPlainText: true, revision: UUID())
        let side = try pane(row)
        let peek = try pane(row, peek: true)
        // Two delivery buttons fit in 191 pt. Adding labeled More takes 274 pt.
        XCTAssertEqual(height(side, width: 290), height(side, width: 380), accuracy: 1)
        XCTAssertEqual(height(peek, width: 290) - height(peek, width: 380), 35, accuracy: 1)
    }

    func testProtectedActionsWrapAsWholeButtonsBelow280Points() async throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let data = Data("Synthetic item".utf8)
        let part = ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(data), byteSize: data.count)
        try await store.insert(ClipItem(contentRefs: [part], primaryType: .credential, byteSize: data.count,
                                        contentHash: crypto.mac(data), encryption: EncryptionMetadata(keyID: crypto.keyID)))
        var settings = AppSettings.default
        settings.requireTouchIDForCredentials = false
        let vm = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto), settings: settings)
        await vm.reload()
        let row = try XCTUnwrap(vm.rows.first)
        let controller = PreviewController()
        controller.bind(to: vm)
        let side = DetailPaneView(detail: nil, row: row, isMaskedForRecording: false, fixedPaneWidth: false,
                                  viewModel: vm, controller: controller)
        // The pane adds 16 pt on either side of the 104 + 8 + 168 pt button row.
        let oneLine = height(side, width: 312)
        XCTAssertEqual(height(side, width: 311) - oneLine, 36, accuracy: 1)
        for revealed in [true, false] {
            vm.toggleReveal(rowID: row.id)
            await vm.revealTask?.value
            XCTAssertEqual(vm.isRevealed(row.id), revealed)
            XCTAssertEqual(height(side, width: 312), oneLine, accuracy: 1)
            XCTAssertEqual(height(side, width: 311), oneLine + 36, accuracy: 1)
        }
    }

    private func proxy(_ availability: FileAvailability) -> HistoryRow {
        HistoryRow(id: UUID(), primaryType: .image, sourceBundleID: nil, sourceAppName: nil,
                   capturedAt: .distantPast, expiresAt: nil, pinned: false, redacted: false,
                   byteSize: 0, preview: "", labels: [], revision: UUID(), fileAvailability: availability)
    }

    func testMaskedMissingProxyDropsTheEntireFooter() throws {
        let available = try pane(proxy(.available), masked: true)
        let missing = try pane(proxy(.inBin), masked: true)
        // The covered bodies match. Only the available row has a 28 pt action with 11 pt insets.
        XCTAssertEqual(height(available, width: 380) - height(missing, width: 380), 51, accuracy: 1)
    }

    func testProxyMoreKeepsRecoveryAndDetailsSeparate() {
        func actions(_ availability: FileAvailability, masked: Bool = false) -> [RowMenuAction] {
            PreviewMoreMenu.sections(row: proxy(availability), locked: false, recording: masked, revealed: false,
                                     transforms: [], canEdit: false, file: false, customExpiration: true)
                .flatMap { $0 }.compactMap(\.action)
        }
        let available = actions(.available)
        XCTAssertTrue(available.contains(.showDetails))
        XCTAssertTrue(available.contains(.showInFinder))
        for state in [FileAvailability.inBin, .deleted, .unavailable] {
            XCTAssertEqual(actions(state), [.relinkProxy, .togglePin, .delete])
            XCTAssertEqual(actions(state, masked: true), [.togglePin, .delete])
        }
    }
}
#endif
