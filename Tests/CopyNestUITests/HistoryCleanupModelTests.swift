// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import CryptoKit
import os
@testable import CopyNestCore
@testable import CopyNestUI

@MainActor
final class HistoryCleanupModelTests: XCTestCase {
    private func fixture() async throws -> (ClipStore, UUID, UUID, UUID) {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        func add(_ n: UInt8, pinned: Bool = false, type: PrimaryType = .text) async throws -> UUID {
            let bytes = Data("fixture \(n)".utf8)
            let item = ClipItem(
                contentRefs: [.init(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
                primaryType: type, sourceAppName: "Notes", pinned: pinned, byteSize: bytes.count,
                contentHash: Data(repeating: n, count: 32), encryption: .init(keyID: crypto.keyID)
            )
            try await store.insert(item)
            return item.id
        }
        let first = try await add(1)
        let pin = try await add(2, pinned: true)
        let protected = try await add(3, type: .personalInfo)
        return (store, first, pin, protected)
    }

    func testReclassifyingOrDeletingWhileReviewingPurgesLoadedRowsWithoutDeleteAttempt() async throws {
        for protect in [true, false] {
            let (store, first, _, _) = try await fixture()
            let model = HistoryCleanupModel(store: store, ifCurrent: { true },
                authorize: { _ in XCTFail("No confirmation requested"); return false },
                onCommitted: { _ in XCTFail("No cleanup authorized") })
            await model.load()
            model.beginReview()
            XCTAssertEqual(model.review?.records.first?.app, "Notes")
            XCTAssertNotNil(model.review?.records.first?.excerpt)
            if protect { let changed = try await store.reclassifyAsCredential(id: first); XCTAssertTrue(changed) }
            else { try await store.delete(id: first) }
            model.checkAccess()
            XCTAssertNil(model.preview)
            XCTAssertNil(model.review)
            XCTAssertTrue(model.selected.isEmpty)
            XCTAssertFalse(model.canCommit)
            await model.load()
            XCTAssertFalse(model.selected.contains(first))
        }
    }

    func testExpiryAndMutationAlsoRevokeOpenAuthorizationBeforeItReturns() async throws {
        for expire in [true, false] {
            let (store, first, _, _) = try await fixture()
            if expire { try await store.setExpiry(Date().addingTimeInterval(0.35), id: first) }
            weak var checking: HistoryCleanupModel?
            let model = HistoryCleanupModel(store: store, ifCurrent: { true }, authorize: { _ in
                do {
                    if expire { try await Task.sleep(for: .milliseconds(430)) }
                    else { let changed = try await store.reclassifyAsCredential(id: first); XCTAssertTrue(changed) }
                } catch { XCTFail("Fixture could not update") }
                checking?.checkAccess()
                XCTAssertTrue(checking?.busy == true)
                XCTAssertNil(checking?.preview)
                XCTAssertNil(checking?.review)
                XCTAssertTrue(checking?.selected.isEmpty == true)
                return true
            }, onCommitted: { _ in XCTFail("A stale review must never delete") })
            checking = model
            await model.load()
            model.beginReview()
            XCTAssertTrue(model.canCommit)
            await model.commit()
            XCTAssertFalse(model.busy)
            XCTAssertNil(model.receipt)
            XCTAssertNil(model.review)
        }
    }

    func testCleanupConnectedBeforePanelCreationRebindsWhenPanelIsBuilt() throws {
        let app = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/CopyNestApp")
        let manager = try String(contentsOf: app.appendingPathComponent("AppDelegate.swift"), encoding: .utf8)
        let cleanup = try String(contentsOf: app.appendingPathComponent("AppDelegate+Cleanup.swift"), encoding: .utf8)
        let panel = try XCTUnwrap(manager.range(of: "self.panelVM = vm"))
        let seed = try XCTUnwrap(manager[panel.upperBound...].range(of: "vm.setLocked("))
        XCTAssertTrue(manager[panel.upperBound..<seed.lowerBound].contains("observeCleanupProtection()"))
        XCTAssertTrue(cleanup.contains("func observeCleanupProtection()"))
        XCTAssertTrue(cleanup.contains("panelVM.$isLocked.combineLatest(panelVM.$isMaskedForRecording)"))
        XCTAssertTrue(cleanup.contains("scheduleStorageRetry()"))
        XCTAssertTrue(manager.contains("retryStorageIfNeeded()"))
    }

    func testSelectMatchesDoesNotBroadenAndCancelPreservesCheckedIDs() async throws {
        let (store, first, pin, protected) = try await fixture()
        var receipts: [HistoryCleanupReceipt] = []
        let model = HistoryCleanupModel(store: store, ifCurrent: { true }, authorize: { _ in true },
                                        onCommitted: { receipts.append($0) })
        model.filters.scope.app = "Note*"
        await model.load()
        model.selectMatches(false)
        model.beginReview()
        XCTAssertNil(model.review)
        model.selectMatches(true)
        XCTAssertEqual(model.selected, [first])
        model.reset(allRecords: true)
        await model.load()
        XCTAssertEqual(model.selected, [first, pin, protected])
        XCTAssertEqual(model.filters.criteria, .allRecords)
        model.select(pin, checked: false)
        model.beginReview()
        XCTAssertEqual(model.review?.protectedCount, 1)
        XCTAssertEqual(model.review?.pinnedCount, 0)
        XCTAssertFalse(model.canCommit)
        await model.commit()
        XCTAssertTrue(receipts.isEmpty)
        model.protectedConfirmed = true
        XCTAssertTrue(model.canCommit)
        model.cancelReview()
        XCTAssertNil(model.review)
        XCTAssertFalse(model.protectedConfirmed)
        XCTAssertEqual(model.selected, [first, protected])
        model.beginReview()
        XCTAssertFalse(model.canCommit)
        model.protectedConfirmed = true
        await model.commit()
        XCTAssertEqual(receipts.count, 1)
        XCTAssertEqual(Set(receipts.first?.removedIDs ?? []), [first, protected])
        XCTAssertEqual(model.receipt?.remainingCount, 1)
        XCTAssertNil(model.preview)
        XCTAssertNil(model.review)
        let remaining = try await store.cleanupPreview(scope: .allRecords, ifCurrent: { true })
        XCTAssertEqual(remaining.records.map(\.id), [pin])
    }

    func testFilterChangeInvalidatesReviewAndBadCustomAmountDisablesIt() async throws {
        let (store, first, _, _) = try await fixture()
        let model = HistoryCleanupModel(store: store, ifCurrent: { true }, authorize: { _ in true },
                                        onCommitted: { _ in XCTFail("No selection was confirmed") })
        await model.load()
        model.beginReview()
        XCTAssertEqual(model.review?.records.map(\.id), [first])
        model.filters.period = .recent
        model.filters.age = .custom
        XCTAssertNil(model.review)
        XCTAssertTrue(model.selected.isEmpty)
        for amount in ["", "0", "1.5", "5001"] {
            model.filters.amount = amount
            await model.load()
            XCTAssertNil(model.preview)
            XCTAssertEqual(model.message, "Enter a whole number from 1 to 5,000.")
            model.beginReview()
            XCTAssertFalse(model.canCommit)
        }
        model.filters.amount = "2"
        await model.load()
        XCTAssertEqual(model.selected, [first])
        XCTAssertNil(model.message)
    }

    func testDeniedAuthorizationDoesNotDeleteAndLockDuringAuthorizationPurgesReview() async throws {
        let (store, _, _, _) = try await fixture()
        let permit = OSAllocatedUnfairLock(initialState: true)
        var calls = 0
        let model = HistoryCleanupModel(store: store, ifCurrent: { permit.withLock { $0 } }, authorize: { review in
            calls += 1
            XCTAssertEqual(review.protectedCount, 1)
            if calls == 1 { return false }
            permit.withLock { $0 = false }
            return true
        }, onCommitted: { _ in XCTFail("Access was revoked") })
        model.reset(allRecords: true)
        await model.load()
        model.beginReview()
        model.protectedConfirmed = true
        await model.commit()
        XCTAssertEqual(calls, 1)
        XCTAssertFalse(model.protectedConfirmed)
        XCTAssertNotNil(model.review)
        model.protectedConfirmed = true
        await model.commit()
        XCTAssertEqual(calls, 2)
        XCTAssertTrue(model.restricted)
        XCTAssertNil(model.preview)
        XCTAssertNil(model.review)
        XCTAssertTrue(model.selected.isEmpty)
        XCTAssertNil(model.receipt)
        let remaining = try await store.cleanupPreview(scope: .allRecords, ifCurrent: { true })
        XCTAssertEqual(remaining.total, 3)
    }

    func testConcurrentPinWhileAuthorizingReturnsToResultsWithoutDeleting() async throws {
        let (store, first, _, _) = try await fixture()
        let model = HistoryCleanupModel(store: store, ifCurrent: { true }, authorize: { _ in
            (try? await store.setPinned(true, id: first)) == true
        }, onCommitted: { _ in XCTFail("A changed selection cannot commit") })
        await model.load()
        model.beginReview()
        await model.commit()
        XCTAssertNil(model.review)
        XCTAssertNil(model.receipt)
        XCTAssertEqual(model.message, "History changed. Review the current selection again.")
        await model.load()
        XCTAssertTrue(model.selected.isEmpty)
        XCTAssertEqual(model.preview?.total, 3)
    }

    func testCloseRevokesFurtherWorkAndForgetsTheQuery() async throws {
        let (store, _, _, _) = try await fixture()
        let model = HistoryCleanupModel(store: store, ifCurrent: { true }, authorize: { _ in true },
                                        onCommitted: { _ in XCTFail("The sheet was closed") })
        model.filters.scope.text = "fixture"
        await model.load()
        model.beginReview()
        XCTAssertNotNil(model.review)
        model.close()
        await model.commit()
        await model.load()
        XCTAssertEqual(model.filters.scope.text, "")
        XCTAssertNil(model.preview)
        XCTAssertNil(model.review)
        XCTAssertNil(model.receipt)
    }
}
