// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import AppKit
import Combine
import CryptoKit
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class PolishHistoryTests: XCTestCase {
    private func fixture(count: Int = 3, pinAfterSecond: Bool = false) async throws -> (ClipStore, HistoryQuery, [UUID]) {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        var ids: [UUID] = []
        for index in 0..<count {
            let bytes = Data("sample \(index)".utf8)
            let item = ClipItem(
                contentRefs: [ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
                primaryType: pinAfterSecond && index == 1 ? .credential : .text,
                capturedAt: Date(timeIntervalSince1970: 1_750_000_000 - Double(index)),
                pinned: pinAfterSecond && index > 2,
                byteSize: bytes.count, contentHash: crypto.mac(bytes),
                encryption: EncryptionMetadata(keyID: crypto.keyID)
            )
            try await store.insert(item)
            if pinAfterSecond && index == 2 { try await store.setPinned(true, id: item.id) }
            ids.append(item.id)
        }
        return (store, HistoryQuery(dbQueue: store.dbQueue, crypto: crypto), ids)
    }

    func testRowAndMenuTransformsRequireTheDisplayedRevisionAndVisibleChoice() async throws {
        let (_, query, ids) = try await fixture(count: 4, pinAfterSecond: true)
        let transform = Transform.builtin(.trimWhitespace)
        let matched = try await query.recent()
        let current = try XCTUnwrap(matched.first(where: { $0.id == ids[0] }))
        let revision = try XCTUnwrap(current.revision)
        let secret = try XCTUnwrap(matched.first(where: { $0.id == ids[1] }))
        let secretRevision = try XCTUnwrap(secret.revision)
        let all = MenuBarPopoverModel(recentClips: matched, availableTransforms: [transform])
        XCTAssertTrue(all.permitsTransform(transform.id, id: ids[0], revision: revision, now: Date()))
        XCTAssertFalse(all.permitsTransform(transform.id, id: ids[0], revision: UUID(), now: Date()))
        XCTAssertFalse(all.permitsTransform(transform.id, id: secret.id, revision: secretRevision, now: Date()))
        XCTAssertFalse(all.permitsTransform(BuiltinTransform.colorFormat.id, id: ids[0], revision: revision, now: Date()))
        let hidden = MenuBarPopoverModel(recentClips: matched, isMaskedForRecording: true,
                                         availableTransforms: [transform])
        XCTAssertTrue(hidden.transformOptions.isEmpty)
        let short = MenuBarPopoverModel(recentClips: matched, menuRecentItemCount: 1, availableTransforms: [transform])
        XCTAssertFalse(short.permitsTransform(transform.id, id: ids[0], revision: revision, now: Date()))
        var requests: [UUID] = []
        let vm = HistoryPanelViewModel(query: query, onPaste: { id, _, choice in
            XCTAssertEqual(choice, transform.id)
            requests.append(id)
        }, availableTransforms: [transform])
        await vm.reload()
        vm.reviewRowTransform(transform.id, id: ids[0], revision: UUID())
        vm.reviewRowTransform(transform.id, id: secret.id, revision: secretRevision)
        vm.reviewRowTransform(BuiltinTransform.colorFormat.id, id: ids[0], revision: revision)
        XCTAssertTrue(requests.isEmpty)
        vm.reviewRowTransform(transform.id, id: ids[0], revision: revision)
        XCTAssertEqual(vm.selectedID, ids[0])
        XCTAssertEqual(requests, [ids[0]])
        vm.isMaskedForRecording = true
        vm.reviewRowTransform(transform.id, id: ids[0], revision: revision)
        XCTAssertEqual(requests, [ids[0]])
    }

    func testMaskedHistoryGroupsDistantPinBeforePagingAndRejectsCrossGroupMove() async throws {
        let (store, query, ids) = try await fixture(count: 501)
        let pin = ids[500]
        try await store.setPinned(true, id: pin)
        let vm = HistoryPanelViewModel(query: query)
        vm.markNeverOpened()
        vm.isMaskedForRecording = true
        vm.requestOpen()
        await vm.reload()
        XCTAssertEqual(vm.rows.count, 500)
        XCTAssertEqual(vm.rows.first?.id, pin)
        XCTAssertNil(vm.rows.first?.shortcutDigit)
        XCTAssertEqual(vm.rows.dropFirst().first?.shortcutDigit, 1)
        XCTAssertTrue(vm.hasMoreRows)
        vm.loadMore()
        await vm.searchTask?.value
        XCTAssertEqual(vm.rows.count, 501)
        XCTAssertTrue(vm.rows.dropFirst().map(\.id).elementsEqual(ids.prefix(500)))
        XCTAssertFalse(vm.hasMoreRows)
        XCTAssertTrue(vm.rows.allSatisfy { $0.preview.isEmpty && $0.sourceAppName == nil })
        XCTAssertNil(vm.detail)

        let menu = try await query.recent(limit: 3, includePreviews: false)
        let moved = try await store.move(id: pin, to: ids[0], visibleIDs: menu.map(\.id), menu: true)
        XCTAssertFalse(moved)
        await vm.reload()
        let manual = try await query.manualMenuOrder()
        let recent = try await query.recent(limit: 3, includePreviews: false)
        let model = MenuBarPopoverModel(recentClips: [recent[1], recent[0], recent[2]],
                                        isMaskedForRecording: true, manualMenuOrder: true)
        XCTAssertFalse(manual)
        XCTAssertEqual(model.visibleRows.map(\.id), [pin, ids[0], ids[1]])
        XCTAssertEqual(vm.rows.prefix(3).map(\.id), model.visibleRows.map(\.id))
    }

    func testOffPageDigitsRespectFilterAndCredentialGateWithMoreThan500Pins() async throws {
        let (store, query, ids) = try await fixture(count: 503, pinAfterSecond: true)
        final class Clock { var now = Date(timeIntervalSince1970: 1_750_000_100) }
        let clock = Clock()
        try await store.setExpiry(clock.now.addingTimeInterval(60), id: ids[0], now: clock.now)
        var delivered: [UUID] = []
        var settings = AppSettings.default
        settings.requireTouchIDForCredentials = true
        let vm = HistoryPanelViewModel(query: query, settings: settings, now: { clock.now },
                                       scheduleReload: { _, _ in AnyCancellable {} },
                                       onPaste: { id, _, _ in delivered.append(id) })
        await vm.reload()
        XCTAssertEqual(vm.rows.count, 500)
        XCTAssertTrue(vm.rows.allSatisfy(\.pinned))
        vm.pasteRow(id: ids[0], asPlainText: false)
        XCTAssertTrue(delivered.isEmpty)
        vm.pasteRow(at: 0, asPlainText: true)
        XCTAssertEqual(delivered, [ids[0]])
        vm.pasteRow(at: 1, asPlainText: false)
        XCTAssertNotNil(vm.pasteGateTask)
        await vm.pasteGateTask?.value
        XCTAssertEqual(delivered, [ids[0]])
        vm.displayMode = .strip
        vm.activeFilter = .text
        await vm.searchTask?.value
        vm.pasteRow(at: 0, asPlainText: false)
        XCTAssertEqual(delivered, [ids[0], ids[0]])
        vm.activeFilter = .credential
        await vm.searchTask?.value
        vm.pasteRow(at: 0, asPlainText: false)
        XCTAssertEqual(delivered, [ids[0], ids[0]])
        vm.activeFilter = .all
        await vm.searchTask?.value
        clock.now = clock.now.addingTimeInterval(61)
        vm.pasteRow(at: 0, asPlainText: false)
        XCTAssertEqual(delivered, [ids[0], ids[0]])
        clock.now = clock.now.addingTimeInterval(-61)
        vm.searchText = "sample 42"
        vm.pasteRow(at: 0, asPlainText: false)
        vm.refilter(searchText: vm.searchText, filter: .all)
        await vm.searchTask?.value
        vm.pasteRow(at: 0, asPlainText: false)
        XCTAssertEqual(delivered, [ids[0], ids[0]])
        vm.setLocked(true)
        vm.pasteRow(at: 0, asPlainText: false)
        XCTAssertEqual(delivered, [ids[0], ids[0]])
    }

    func testReviewedTransformMustBeAvailableAndUnlocked() async throws {
        let (_, query, _) = try await fixture()
        let trim = BuiltinTransform.trimWhitespace
        let pretty = BuiltinTransform.jsonPretty
        let vm = HistoryPanelViewModel(query: query, availableTransforms: [.builtin(trim), .builtin(pretty)])
        vm.recordReviewedTransform(trim.id)
        vm.recordReviewedTransform(pretty.id)
        XCTAssertEqual(vm.lastTransformID, pretty.id)
        vm.setAvailableTransforms([.builtin(pretty)])
        vm.recordReviewedTransform(trim.id)
        XCTAssertEqual(vm.lastTransformID, pretty.id)
        vm.setLocked(true)
        vm.recordReviewedTransform(pretty.id)
        XCTAssertNil(vm.lastTransformID)
    }

    func testHistoryStripAndMaskedMenuSharePinOrderAndOriginalDigits() async throws {
        let (store, query, ids) = try await fixture()
        var delivered: [UUID] = []
        let vm = HistoryPanelViewModel(query: query, onPaste: { id, _, _ in delivered.append(id) })
        await vm.reload()
        XCTAssertEqual(vm.rows.map(\.id), ids)
        try await store.setPinned(true, id: ids[1])
        await vm.reload()
        let masked = try await query.recent(includePreviews: false)
        let menu = MenuBarPopoverModel(recentClips: masked, isMaskedForRecording: true)
        XCTAssertEqual(menu.visibleRows.map(\.id), [ids[1], ids[0], ids[2]])
        XCTAssertEqual(vm.rows.map(\.id), menu.visibleRows.map(\.id))
        XCTAssertEqual(vm.rows.map(\.shortcutDigit), [2, 1, 3])
        var moves: [UUID] = []
        vm.onMoveRow = { id, _, _ in moves.append(id) }
        vm.moveRow(id: ids[1], to: ids[0])
        XCTAssertTrue(moves.isEmpty)
        vm.moveRow(id: ids[2], to: ids[0])
        XCTAssertEqual(moves, [ids[2]])
        vm.displayMode = .strip
        XCTAssertEqual(vm.stripRows.map(\.id), menu.visibleRows.map(\.id))
        vm.select(ids[1])
        vm.moveSelection(by: 1)
        XCTAssertEqual(vm.selectedID, ids[0])
        vm.pasteRow(at: 1, asPlainText: false)
        XCTAssertEqual(delivered, [ids[1]])
        XCTAssertNil(menu.shortcutTarget(index: 1), "A masked menu preserves numbering without delivering")
        let visible = MenuBarPopoverModel(recentClips: masked)
        XCTAssertEqual(visible.shortcutTarget(index: 1)?.id, ids[1])
        try await store.setPinned(false, id: ids[1])
        await vm.reload()
        XCTAssertEqual(vm.rows.map(\.id), ids)
        let restored = try await query.recent(includePreviews: false)
        XCTAssertEqual(restored.map(\.id), ids)
    }

    func testReboundPeekMatchesEmptySearchAndRespectsDraftsAndDisabledPeek() {
        var preferences = ShortcutPreferences()
        preferences.bindings[.peek] = LocalShortcut(key: "space", modifiers: .shift)
        XCTAssertTrue(preferences.isValid)
        func key(_ flags: NSEvent.ModifierFlags, empty: Bool, enabled: Bool = true) -> PanelKeyCommand? {
            PanelKeyCommand.resolve(key: 49, characters: " ", flags: flags, mode: .full,
                                    editing: true, locked: false, preferences: preferences,
                                    emptySearch: empty, peekEnabled: enabled)
        }
        XCTAssertEqual(key(.shift, empty: true), .peek)
        XCTAssertNil(key([], empty: true))
        XCTAssertNil(key(.shift, empty: false))
        XCTAssertNil(key(.shift, empty: true, enabled: false))
        XCTAssertNil(EditorCommand.resolve(key: 49, characters: " ", modifiers: .shift))
    }

    func testSpaceWorksWithoutSidePreviewEvenIfClickToPasteIsOn() async throws {
        let (_, query, ids) = try await fixture()
        var settings = AppSettings.default
        settings.previewPaneEnabled = false
        let vm = HistoryPanelViewModel(query: query, settings: settings)
        await vm.reload()
        vm.togglePeek()
        XCTAssertEqual(vm.peekedID, ids[0])
        vm.clickRow(id: ids[1])
        XCTAssertNil(vm.peekedID)
        vm.settings.peekOnClick = true
        vm.settings.pasteOnSelect = true
        vm.togglePeek()
        XCTAssertEqual(vm.peekedID, ids[1])
        vm.settings.pasteOnSelect = false
        vm.settings.previewPaneEnabled = true
        vm.togglePeek()
        await vm.detailTask?.value
        XCTAssertNil(vm.peekedID)
        XCTAssertEqual(vm.detail?.id, ids[1])
        vm.settings.previewPaneEnabled = false
        vm.togglePeek()
        XCTAssertEqual(vm.peekedID, ids[1])
        vm.settings.peekOnClick = false
        XCTAssertNil(vm.peekedID)
        XCTAssertNil(vm.detail)
    }

    func testChangingLayoutToStripKeepsPeekAvailableAndDoesNotReadTheNextItem() async throws {
        let (_, query, ids) = try await fixture()
        let vm = HistoryPanelViewModel(query: query)
        await vm.reload()
        vm.displayMode = .strip
        vm.togglePeek()
        XCTAssertEqual(vm.peekedID, ids[0])
        await vm.detailTask?.value
        XCTAssertEqual(vm.detail?.id, ids[0])
        vm.moveSelection(by: 1)
        XCTAssertEqual(vm.selectedID, ids[1])
        XCTAssertNil(vm.peekedID)
        XCTAssertNil(vm.detail)
        vm.setLocked(true)
        vm.togglePeek()
        XCTAssertNil(vm.peekedID)
    }

    func testEnabledSpaceAndClicksShareOnePeekAndConcealOnClose() async throws {
        let (_, query, ids) = try await fixture()
        var settings = AppSettings.default
        settings.previewPaneEnabled = false
        settings.peekOnClick = true
        let vm = HistoryPanelViewModel(query: query, settings: settings)
        await vm.reload()
        vm.togglePeek()
        await vm.detailTask?.value
        XCTAssertEqual(vm.peekedID, ids[0])
        XCTAssertEqual(vm.detail?.id, ids[0])
        vm.clickRow(id: ids[1])
        await vm.detailTask?.value
        XCTAssertEqual(vm.peekedID, ids[1])
        XCTAssertEqual(vm.detail?.id, ids[1])
        vm.togglePeek()
        XCTAssertNil(vm.peekedID)
        XCTAssertNil(vm.detail)
        vm.togglePeek()
        vm.moveSelection(by: 1)
        XCTAssertEqual(vm.peekedID, ids[2])
        await vm.detailTask?.value
        XCTAssertEqual(vm.detail?.id, ids[2])
        vm.togglePeek()
        vm.setLocked(true)
        XCTAssertNil(vm.detail)
        XCTAssertNil(vm.peekedID)
    }

    func testMissingMenuProxiesOnlyOfferRelinkWhenVisibleAndNeverDeliver() {
        let rows = [FileAvailability.available, .inBin, .deleted, .unavailable].enumerated().map { index, status in
            HistoryRow(id: UUID(), primaryType: .file, sourceBundleID: nil, sourceAppName: nil,
                       capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
                       byteSize: 0, preview: "", labels: [], quickNumber: index + 1, fileAvailability: status)
        }
        for masked in [false, true] {
            for pasteOnClick in [false, true] {
                let model = MenuBarPopoverModel(recentClips: rows, isMaskedForRecording: masked,
                                                menuPasteOnSelect: pasteOnClick)
                var delivered: [UUID] = []
                var actions: [MenuBarController.ClipAction] = []
                let menu = MenuBarPopoverContent(model: model, onAction: { action in
                    if case .pasteClip(let id) = action { delivered.append(id) }
                }, onClipAction: { actions.append($0) })
                for (index, row) in rows.enumerated() {
                    menu.activateRow(row)
                    XCTAssertEqual(model.shortcutTarget(index: index)?.id, index == 0 && !masked ? row.id : nil)
                }
                XCTAssertEqual(delivered, pasteOnClick && !masked ? [rows[0].id] : [])
                var expected: [MenuBarController.ClipAction] = pasteOnClick ? [] : [.select(rows[0].id)]
                if !masked {
                    for missing in rows.dropFirst() { expected.append(.relinkProxy(missing.id)) }
                }
                XCTAssertEqual(actions, expected)
            }
        }
    }
}
#endif
