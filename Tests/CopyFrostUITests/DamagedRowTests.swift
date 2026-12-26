// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import Combine
import CryptoKit
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

/// A record that fails its signature check shows no metadata and offers Delete alone.
@MainActor
final class DamagedRowTests: XCTestCase {
    @MainActor
    private final class Effects {
        var deleted: [UUID] = []
        var other = 0
        var moves: [[UUID]] = []
    }

    private func harness(strip: Bool = false) async throws -> (HistoryPanelViewModel, Effects, UUID) {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        var bad = UUID()
        for (age, text) in ["damaged note", "north note", "south note"].enumerated() {
            let data = Data(text.utf8)
            let item = ClipItem(
                contentRefs: [.init(uti: PasteboardUTI.utf8PlainText, storage: .inline(data), byteSize: data.count)],
                primaryType: .text, sourceBundleID: "example.notes", sourceAppName: "Synthetic Notes",
                capturedAt: Date().addingTimeInterval(-60 * Double(age + 1)), byteSize: data.count,
                contentHash: crypto.mac(data), encryption: EncryptionMetadata(keyID: crypto.keyID))
            try await store.insert(item)
            if age == 0 { bad = item.id }
        }
        let id = bad.uuidString
        try await store.dbQueue.write { db in
            try db.execute(sql: "UPDATE items SET source_bundle_id = 'changed' WHERE id = ?", arguments: [id])
        }
        let effects = Effects()
        let vm = HistoryPanelViewModel(
            query: HistoryQuery(store: store), settings: .default, scheduleReload: { _, _ in AnyCancellable {} },
            onPaste: { _, _, _ in effects.other += 1 }, onPin: { _ in effects.other += 1 },
            onDelete: { effects.deleted.append($0) }, onSetTTL: { _, _ in effects.other += 1 },
            onMoveToSecure: { _ in effects.other += 1 })
        vm.onMoveRow = { _, _, ids in effects.moves.append(ids) }
        if strip { vm.displayMode = .strip }
        await vm.reload()
        return (vm, effects, bad)
    }

    func testHistoryAndStripShowItLastWithoutADigit() async throws {
        for strip in [false, true] {
            let (vm, _, bad) = try await harness(strip: strip)
            XCTAssertEqual(vm.loadState, .loaded)
            let rows = strip ? vm.stripRows : vm.rows
            XCTAssertEqual(rows.count, 3)
            XCTAssertEqual(rows.last, HistoryRow(damaged: bad))
            XCTAssertEqual(rows.map(\.shortcutDigit), [1, 2, nil])
        }
    }

    func testDeleteAsksTheUsualQuestionAndIsTheOnlyThingThatWorks() async throws {
        for strip in [false, true] {
            let (vm, effects, bad) = try await harness(strip: strip)
            let good = try XCTUnwrap(vm.rows.first).id
            vm.select(bad)
            vm.pasteRow(id: bad, asPlainText: false)
            vm.togglePin(rowID: bad)
            vm.setTTL(rowID: bad, choice: .oneHour)
            vm.ask(.moveToSecrets, rowID: bad)
            vm.ask(.neverCapture, rowID: bad)
            XCTAssertNil(vm.pendingConfirmation)
            vm.moveRow(id: bad, to: good)
            vm.moveRow(id: good, to: bad)
            XCTAssertTrue(effects.moves.isEmpty)

            vm.ask(.delete, rowID: bad)
            let question = try XCTUnwrap(vm.pendingConfirmation)
            XCTAssertEqual(question.title, "Remove this item?")
            XCTAssertEqual(question.name, "Can\u{2019}t read this item")
            XCTAssertTrue(effects.deleted.isEmpty)
            vm.confirm(question)
            XCTAssertEqual(effects.deleted, [bad])
            XCTAssertEqual(effects.other, 0)
        }
    }

    func testReorderingTheOthersLeavesItOut() async throws {
        let (vm, effects, bad) = try await harness()
        let good = vm.rows.filter { !$0.isDamaged }.map(\.id)
        vm.moveRow(id: good[1], to: good[0])
        XCTAssertEqual(effects.moves, [good])
        XCTAssertFalse(good.contains(bad))
    }

    func testMenusAndRowButtonsOfferDeleteAlone() async throws {
        let row = HistoryRow(damaged: UUID())
        for masked in [false, true] {
            let menu = RowMenuModel.sections(for: row, isLocked: false, isMasked: masked).flatMap { $0 }
            XCTAssertEqual(menu.map(\.action), [.delete])
            XCTAssertEqual(menu.map(\.title), ["Delete"])
            let more = PreviewMoreMenu.sections(row: row, locked: false, recording: masked, revealed: false,
                                                canEdit: false, file: false, customExpiration: true).flatMap { $0 }
            XCTAssertEqual(more.map(\.action), [.delete])
        }
        XCTAssertTrue(RowMenuModel.sections(for: row, isLocked: true).isEmpty)
        let buttons = HistoryRowView(row: row, isSelected: true, isMasked: false, inlineActions: true).visibleActions
        XCTAssertTrue(buttons.contains(.delete))
        XCTAssertTrue(buttons.allSatisfy { $0 == .delete || $0 == .more })
        XCTAssertEqual(clipAccessibilityLabel(row, masked: false, number: nil), "Can\u{2019}t read this item")

        let (vm, _, bad) = try await harness()
        vm.select(bad)
        XCTAssertFalse(HistoryFooterAction.pin.isVisible(in: vm))
        vm.select(try XCTUnwrap(vm.rows.first).id)
        XCTAssertTrue(HistoryFooterAction.pin.isVisible(in: vm))
    }

    func testTheAppDeletesARecordWithoutARevisionOnlyAsADamagedOne() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(contentsOf: root.appendingPathComponent("Sources/CopyFrostApp/AppDelegate.swift"),
                                encoding: .utf8)
        XCTAssertTrue(source.contains("guard row?.isDamaged == true else { return false }"))
        XCTAssertTrue(source.contains("store.deleteDamaged(id: rowID, ifCurrent: { valid() && isCurrent() })"))
    }

    func testCleanUpNamesItWithoutADateAndRemoveUnpinnedLeavesItOut() async throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        var ids: [UUID] = []
        for text in ["damaged note", "north note"] {
            let data = Data(text.utf8)
            let item = ClipItem(
                contentRefs: [.init(uti: PasteboardUTI.utf8PlainText, storage: .inline(data), byteSize: data.count)],
                primaryType: .text, byteSize: data.count, contentHash: crypto.mac(data),
                encryption: EncryptionMetadata(keyID: crypto.keyID))
            try await store.insert(item)
            ids.append(item.id)
        }
        let id = ids[0].uuidString
        try await store.dbQueue.write { db in
            try db.execute(sql: "UPDATE items SET source_bundle_id = 'changed' WHERE id = ?", arguments: [id])
        }
        let found = try await store.cleanupPreview(scope: .init(), ifCurrent: { true })
        let record = try XCTUnwrap(found.records.last)
        XCTAssertEqual(record.id, ids[0])
        XCTAssertEqual(CleanupText.title(record), "Can\u{2019}t read this item")
        XCTAssertEqual(CleanupText.detail(record, exact: true), "")
        XCTAssertEqual(CleanupText.spoken(record), "Can\u{2019}t read this item")
        XCTAssertEqual(CleanupText.help(record), "Can\u{2019}t read this item")
        XCTAssertEqual(CleanupBreakdown([record]).label, "Unreadable item\u{00A0}1")
        let review = try store.reviewCleanup(preview: found, selectedIDs: [ids[0]], ifCurrent: { true })
        XCTAssertFalse(CleanupText.facts(review).contains { $0.label == "Captured" })

        let model = HistoryCleanupModel(store: store, ifCurrent: { true }, authorize: { _ in true },
                                        onCommitted: { _ in }, onRevoked: { _ in })
        await model.load()
        XCTAssertEqual(model.preview?.records.count, 2)
        XCTAssertFalse(model.offersOther, "it has no type to filter by")
        await model.beginUnpinnedReview()
        XCTAssertEqual(model.review?.records.map(\.id), [ids[1]])
    }
}
#endif
