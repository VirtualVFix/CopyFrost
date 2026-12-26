// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import Combine
import CryptoKit
import GRDB
import os
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class HistoryCleanupModelTests: XCTestCase {
    private let changed = "History changed. Review the current selection again."

    private struct Fixture {
        let store: ClipStore
        let crypto: CryptoBox

        @discardableResult
        func add(_ text: String, type: PrimaryType = .text, pinned: Bool = false,
                 capturedAt: Date = Date()) async throws -> UUID {
            let bytes = Data(text.utf8)
            let item = ClipItem(
                contentRefs: [.init(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
                primaryType: type, sourceAppName: "Notes", capturedAt: capturedAt, pinned: pinned, byteSize: bytes.count,
                contentHash: Data((0..<32).map { _ in UInt8.random(in: .min ... .max) }),
                encryption: .init(keyID: crypto.keyID)
            )
            try await store.insert(item)
            return item.id
        }

        func count() async throws -> Int {
            try await store.cleanupPreview(scope: .allRecords, ifCurrent: { true }).total
        }
    }

    private func empty() throws -> Fixture {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        return Fixture(store: try ClipStore(databasePath: ":memory:", crypto: crypto), crypto: crypto)
    }

    /// One ordinary, one pinned and one protected record.
    private func fixture() async throws -> (Fixture, UUID, UUID, UUID) {
        let box = try empty()
        let first = try await box.add("alpha fixture")
        let pin = try await box.add("beta fixture", pinned: true)
        let protected = try await box.add("gamma fixture", type: .personalInfo)
        return (box, first, pin, protected)
    }

    private func makeModel(
        _ box: Fixture, ifCurrent: @escaping @Sendable () -> Bool = { true },
        authorize: @escaping @MainActor (HistoryCleanupAuthorization) async -> Bool = { _ in true },
        onCommitted: @escaping @MainActor (HistoryCleanupReceipt) -> Void = { _ in XCTFail("Nothing was confirmed") },
        onRevoked: @escaping @MainActor (CleanupDraft) -> Void = { _ in }
    ) -> HistoryCleanupModel {
        HistoryCleanupModel(store: box.store, ifCurrent: ifCurrent, authorize: authorize,
                            onCommitted: onCommitted, onRevoked: onRevoked)
    }

    func testAllMatchesStartCheckedExceptProtectedRecords() async throws {
        let (box, first, pin, protected) = try await fixture()
        let model = makeModel(box)
        await model.load()
        XCTAssertEqual(Set(model.preview?.records.map(\.id) ?? []), [first, protected])
        XCTAssertEqual(model.selected, [first])
        XCTAssertEqual(model.selection.protectedCount, 0)
        XCTAssertEqual(model.selection.counts, [.text: 1])
        model.filters.scope.includePinned = true
        await model.load()
        XCTAssertEqual(model.selected, [first, pin])
        XCTAssertNil(model.dialog)
    }

    func testOtherIsOfferedOnlyWhileTheReviewedListHoldsSuchRecords() async throws {
        let (box, _, _, _) = try await fixture()
        let model = makeModel(box)
        await model.load()
        XCTAssertFalse(model.offersOther, "known and protected kinds only")

        try await box.add("delta fixture", type: .other, capturedAt: Date(timeIntervalSinceNow: -10 * 86400))
        model.refresh()
        await model.load()
        XCTAssertTrue(model.offersOther)

        // Narrowing by type hides the record, but the chip stays so it can be added to the choice.
        model.filters.scope.types = [.text]
        await model.load()
        XCTAssertTrue(model.offersOther)
        model.filters.scope.types = []
        model.filters.period = .recent
        model.filters.age = .day
        await model.load()
        XCTAssertFalse(model.offersOther, "none within the chosen time")

        // A chosen chip stays, or it could not be switched off.
        model.filters.scope.types = [.other]
        await model.load()
        XCTAssertTrue(model.offersOther)

        model.reset()
        await model.load()
        XCTAssertTrue(model.offersOther)
        model.close()
        XCTAssertFalse(model.offersOther, "a closed pane says nothing about History")
    }

    func testTotalsDescribeTheWholeHistoryAndOutlastAFilterChange() async throws {
        let (box, _, _, _) = try await fixture()
        let model = makeModel(box)
        XCTAssertNil(model.totals)
        await model.load()
        XCTAssertEqual(model.totals, HistoryCleanupModel.Totals(all: 3, unpinned: 2))
        model.filters.scope.query = "nothing matches this"
        XCTAssertEqual(model.totals, HistoryCleanupModel.Totals(all: 3, unpinned: 2))
        await model.load()
        XCTAssertEqual(model.preview?.records.count, 0)
        XCTAssertEqual(model.totals, HistoryCleanupModel.Totals(all: 3, unpinned: 2))
        model.close()
        XCTAssertNil(model.totals, "a closed pane keeps no counts")
    }

    func testACheckOnAnOrdinaryRecordNeverCarriesOverOnceItIsProtected() async throws {
        for deselectFirst in [false, true] {
            let (box, first, _, protected) = try await fixture()
            let other = try await box.add("delta fixture")
            let model = makeModel(box)
            await model.load()
            if deselectFirst { model.selectMatches(false) } else { model.select(first, checked: false) }
            model.select(first, checked: true)
            model.select(protected, checked: true)
            XCTAssertTrue(model.selected.contains(first))

            let moved = try await box.store.reclassifyAsCredential(id: first)
            XCTAssertTrue(moved)
            model.refresh()
            XCTAssertTrue(model.selected.isEmpty)
            await model.load()
            XCTAssertTrue(model.preview?.records.first { $0.id == first }?.isProtected == true)
            XCTAssertFalse(model.selected.contains(first), "a checkmark must not follow a record into protection")
            XCTAssertTrue(model.selected.contains(protected), "positive control: an explicit protected check stays")
            XCTAssertEqual(model.selected.contains(other), !deselectFirst)
        }
    }

    func testAnUncheckedRecordStaysUncheckedAfterItChanges() async throws {
        let (box, first, _, _) = try await fixture()
        let second = try await box.add("delta fixture")
        let model = makeModel(box)
        await model.load()
        model.select(first, checked: false)
        try await box.store.setExpiry(Date().addingTimeInterval(3600), id: first)
        let added = try await box.add("epsilon fixture")
        model.refresh()
        await model.load()
        XCTAssertEqual(model.selected, [second, added])
        let moved = try await box.store.reclassifyAsCredential(id: first)
        XCTAssertTrue(moved)
        model.refresh()
        await model.load()
        XCTAssertEqual(model.selected, [second, added])
    }

    func testSelectAllAndDeselectAllTouchOnlyTheCurrentMatches() async throws {
        let (box, first, _, protected) = try await fixture()
        let second = try await box.add("delta fixture")
        let model = makeModel(box)
        model.filters.scope.query = "alpha"
        await model.load()
        model.selectMatches(false)
        XCTAssertTrue(model.selected.isEmpty)
        model.beginReview()
        XCTAssertNil(model.review)
        XCTAssertEqual(model.filters.scope.query, "alpha")

        model.filters.scope.query = ""
        await model.load()
        XCTAssertEqual(model.selected, [second])

        model.selectMatches(false)
        model.filters.scope.query = "alpha"
        await model.load()
        model.selectMatches(true)
        XCTAssertEqual(model.selected, [first])
        XCTAssertEqual(model.filters.scope.query, "alpha")
        model.filters.scope.query = ""
        await model.load()
        XCTAssertEqual(model.selected, [first])

        model.selectMatches(true)
        XCTAssertEqual(model.selected, [first, second, protected])
        model.selectMatches(false)
        XCTAssertTrue(model.selected.isEmpty)
    }

    func testSelectionSurvivesPagesAndAFilterChangeReturnsToTheFirstPage() async throws {
        let box = try empty()
        var ids: [UUID] = []
        for index in 0..<120 {
            ids.append(try await box.add("row \(index)", capturedAt: Date(timeIntervalSinceNow: -Double(index))))
        }
        let model = makeModel(box)
        await model.load()
        model.page = 2
        model.select(ids[110], checked: false)
        model.page = 0
        model.select(ids[0], checked: false)
        model.page = 1
        XCTAssertEqual(model.selected, Set(ids).subtracting([ids[0], ids[110]]))
        model.refresh()
        await model.load()
        XCTAssertEqual(model.page, 1, "a change elsewhere keeps the page")
        XCTAssertEqual(model.selected, Set(ids).subtracting([ids[0], ids[110]]))
        model.filters.scope.query = "row"
        XCTAssertEqual(model.page, 0)
        await model.load()
        XCTAssertEqual(model.selected, Set(ids).subtracting([ids[0], ids[110]]))
    }

    func testUnpinnedReviewIgnoresTheFiltersAndCancelLeavesThemAlone() async throws {
        let (box, first, pin, protected) = try await fixture()
        let second = try await box.add("delta fixture")
        var receipts: [HistoryCleanupReceipt] = []
        let model = makeModel(box, onCommitted: { receipts.append($0) })
        model.filters.scope.query = "delta"
        model.filters.scope.types = [.text]
        model.filters.scope.includePinned = true
        await model.load()
        model.select(second, checked: false)
        let filters = model.filters

        await model.beginUnpinnedReview()
        XCTAssertEqual(model.dialog, .review)
        XCTAssertTrue(model.reviewsUnpinned)
        XCTAssertEqual(Set(model.review?.records.map(\.id) ?? []), [first, second, protected])
        XCTAssertFalse(model.canCommit)
        model.cancelReview()
        XCTAssertNil(model.dialog)
        XCTAssertFalse(model.reviewsUnpinned)
        XCTAssertEqual(model.filters, filters)
        XCTAssertEqual(model.preview?.records.map(\.id), [second])
        XCTAssertTrue(model.selected.isEmpty)
        XCTAssertTrue(receipts.isEmpty)

        await model.beginUnpinnedReview()
        model.reviewProtected()
        await model.commit()
        XCTAssertEqual(receipts.count, 1)
        XCTAssertEqual(Set(receipts.first?.removedIDs ?? []), [first, second, protected])
        XCTAssertEqual(model.filters, filters)
        let remaining = try await box.store.cleanupPreview(scope: .allRecords, ifCurrent: { true })
        XCTAssertEqual(remaining.records.map(\.id), [pin])
    }

    func testAChangeWhileTheUnpinnedReviewLoadsAsksForTheListAgain() async throws {
        let (box, _, _, _) = try await fixture()
        let model = makeModel(box)
        await model.load()
        let started = OSAllocatedUnfairLock(initialState: false)
        try await whileStoreIsBusy(box.store) {
            let running = Task {
                started.withLock { $0 = true }
                await model.beginUnpinnedReview()
            }
            _ = await reachedTestGate { started.withLock { $0 } }
            XCTAssertTrue(model.busy)
            model.refresh()
            let ignored = model.generation
            await model.load()
            XCTAssertNil(model.preview, "the view's reload is ignored while busy")
            return (running, ignored)
        } after: { pending in
            let (running, ignored) = pending
            await running.value
            XCTAssertNil(model.review)
            XCTAssertNotEqual(model.generation, ignored, "nothing else would make the view load the list again")
        }
    }

    func testCancellingAnUnpinnedReviewOpenedBeforeTheReloadStillLoadsTheList() async throws {
        let (box, _, _, _) = try await fixture()
        let model = makeModel(box)
        await model.load()
        model.filters.scope.query = "alpha"
        // The removal button stays enabled while the view waits to reload.
        await model.beginUnpinnedReview()
        XCTAssertEqual(model.dialog, .review)
        let skipped = model.generation
        await model.load()
        model.cancelReview()
        XCTAssertTrue(model.preview != nil || model.generation != skipped,
                      "the list would stay loading: nothing asks for it again")
    }

    func testAFilterChangeWhileLoadingNeverShowsTheOldResult() async throws {
        let (box, _, _, _) = try await fixture()
        let model = makeModel(box)
        await model.load()
        var shown: [String] = []
        let sink = model.$preview.dropFirst().sink { if let query = $0?.scope.query { shown.append(query) } }
        defer { sink.cancel() }
        model.filters.scope.query = "alpha"
        let started = OSAllocatedUnfairLock(initialState: false)
        try await whileStoreIsBusy(box.store) {
            let stale = Task {
                started.withLock { $0 = true }
                await model.load()
            }
            _ = await reachedTestGate { started.withLock { $0 } }
            model.filters.scope.query = "gamma"
            return stale
        } after: { stale in
            await stale.value
        }
        XCTAssertNil(model.preview)
        XCTAssertNil(model.message)
        XCTAssertTrue(model.selected.isEmpty)
        await model.load()
        XCTAssertEqual(shown, ["gamma"])
    }

    /// Hold the database queue so a load stays suspended while the caller changes state.
    private func whileStoreIsBusy<Pending>(
        _ store: ClipStore, _ during: @MainActor () async -> Pending, after: @MainActor (Pending) async -> Void
    ) async throws {
        let (started, signal) = AsyncStream<Void>.makeStream()
        let release = DispatchSemaphore(value: 0)
        let queue = store.dbQueue
        queue.asyncWriteWithoutTransaction { _ in
            signal.yield(())
            XCTAssertEqual(release.wait(timeout: .now() + 5), .success)
        }
        for await _ in started { break }
        let pending = await during()
        release.signal()
        await after(pending)
    }

    func testProtectedRecordsNeedASecondConfirmationAndCancelEndsTheWholeReview() async throws {
        let (box, first, pin, protected) = try await fixture()
        var asked: [HistoryCleanupAuthorization] = []
        var allow = false
        var receipts: [HistoryCleanupReceipt] = []
        let model = makeModel(box, authorize: { asked.append($0); return allow }, onCommitted: { receipts.append($0) })
        await model.load()
        model.select(protected, checked: true)
        model.beginReview()
        XCTAssertEqual(model.dialog, .review)
        XCTAssertEqual(model.review?.protectedCount, 1)
        XCTAssertFalse(model.canCommit)
        await model.commit()
        XCTAssertTrue(asked.isEmpty)

        model.reviewProtected()
        XCTAssertEqual(model.dialog, .protected)
        XCTAssertTrue(model.canCommit)
        model.cancelReview()
        XCTAssertNil(model.dialog)
        XCTAssertNil(model.review)
        XCTAssertFalse(model.confirmingProtected)
        XCTAssertEqual(model.selected, [first, protected])

        model.beginReview()
        XCTAssertFalse(model.canCommit)
        model.reviewProtected()
        await model.commit()
        XCTAssertEqual(asked.count, 1)
        XCTAssertEqual(asked.first?.selectedIDs, [first, protected])
        XCTAssertEqual(asked.first?.protectedCount, 1)
        XCTAssertEqual(model.dialog, .review, "a denied prompt goes back to the first confirmation")
        XCTAssertFalse(model.canCommit)
        XCTAssertEqual(model.message, "Deletion wasn’t authorized. Nothing was removed.")
        XCTAssertTrue(receipts.isEmpty)
        let untouched = try await box.count()
        XCTAssertEqual(untouched, 3)

        allow = true
        model.reviewProtected()
        await model.commit()
        XCTAssertEqual(receipts.count, 1)
        XCTAssertEqual(Set(receipts.first?.removedIDs ?? []), [first, protected])
        let remaining = try await box.store.cleanupPreview(scope: .allRecords, ifCurrent: { true })
        XCTAssertEqual(remaining.records.map(\.id), [pin])
    }

    func testAnOrdinaryReviewHasNoProtectedStep() async throws {
        let (box, _, _, _) = try await fixture()
        let model = makeModel(box)
        await model.load()
        model.beginReview()
        model.reviewProtected()
        XCTAssertEqual(model.dialog, .review)
        XCTAssertFalse(model.confirmingProtected)
        XCTAssertTrue(model.canCommit)
    }

    func testAfterACommitFiltersStayAndNothingIsChecked() async throws {
        let (box, first, _, _) = try await fixture()
        try await box.add("delta fixture")
        var receipts = 0
        let model = makeModel(box, onCommitted: { _ in receipts += 1 })
        model.filters.scope.query = "fixture"
        model.filters.scope.types = [.text]
        await model.load()
        let filters = model.filters
        model.select(first, checked: true)
        let second = try XCTUnwrap(model.selected.first { $0 != first })
        model.select(second, checked: false)
        model.beginReview()
        await model.commit()
        XCTAssertEqual(receipts, 1)
        XCTAssertEqual(model.dialog, .receipt)
        XCTAssertEqual(model.receipt?.removedIDs, [first])
        XCTAssertEqual(model.receipt?.remainingCount, 3)
        XCTAssertEqual(model.filters, filters)
        XCTAssertNil(model.review)
        XCTAssertFalse(model.busy)
        await model.load()
        XCTAssertEqual(model.preview?.records.map(\.id), [second])
        XCTAssertTrue(model.selected.isEmpty)
        model.finish()
        XCTAssertNil(model.receipt)
        XCTAssertNil(model.dialog)
        XCTAssertEqual(model.filters, filters)
        XCTAssertTrue(model.selected.isEmpty)

        // A check made in the cleared list does not follow the record into protection either.
        model.filters.scope = HistoryCleanupScope()
        await model.load()
        model.select(second, checked: true)
        XCTAssertEqual(model.selected, [second])
        let moved = try await box.store.reclassifyAsCredential(id: second)
        XCTAssertTrue(moved)
        model.refresh()
        await model.load()
        XCTAssertTrue(model.selected.isEmpty)
    }

    func testDialogShowsProgressOnlyFromOneHundredRecords() async throws {
        for (count, expected) in [(99, CleanupDialog.review), (100, .removing)] {
            let box = try empty()
            for index in 0..<count { try await box.add("row \(index)") }
            var seen: [CleanupDialog?] = []
            weak var observed: HistoryCleanupModel?
            let model = makeModel(box, authorize: { _ in
                seen.append(observed?.dialog)
                XCTAssertTrue(observed?.busy == true)
                XCTAssertTrue(observed?.removing == false)
                return true
            }, onCommitted: { _ in seen.append(observed?.dialog) })
            observed = model
            await model.load()
            seen.append(model.dialog)
            model.beginReview()
            seen.append(model.dialog)
            await model.commit()
            seen.append(model.dialog)
            model.finish()
            seen.append(model.dialog)
            XCTAssertEqual(seen, [nil, .review, .review, expected, .receipt, nil], "\(count)")
            XCTAssertFalse(model.removing)
        }
    }

    func testReclassifyingOrDeletingWhileReviewingPurgesLoadedRowsWithoutDeleteAttempt() async throws {
        for protect in [true, false] {
            let (box, first, _, _) = try await fixture()
            let model = makeModel(box, authorize: { _ in XCTFail("No confirmation requested"); return false })
            await model.load()
            model.beginReview()
            XCTAssertEqual(model.review?.records.first?.app, "Notes")
            XCTAssertNotNil(model.review?.records.first?.excerpt)
            if protect {
                let moved = try await box.store.reclassifyAsCredential(id: first)
                XCTAssertTrue(moved)
            } else {
                try await box.store.delete(id: first)
            }
            model.checkAccess()
            XCTAssertNil(model.preview)
            XCTAssertNil(model.review)
            XCTAssertNil(model.dialog)
            XCTAssertTrue(model.selected.isEmpty)
            XCTAssertFalse(model.canCommit)
            await model.load()
            XCTAssertFalse(model.selected.contains(first))
        }
    }

    func testAHistoryChangeDuringAReviewClosesItAndSaysWhy() async throws {
        for unpinned in [false, true] {
            let (box, _, _, _) = try await fixture()
            let model = makeModel(box, authorize: { _ in XCTFail("No confirmation requested"); return false })
            await model.load()
            if unpinned { await model.beginUnpinnedReview() } else { model.beginReview() }
            XCTAssertEqual(model.dialog, .review)
            try await box.add("new capture")
            model.checkAccess()
            XCTAssertNil(model.dialog)
            XCTAssertNil(model.review)
            XCTAssertFalse(model.reviewsUnpinned)
            XCTAssertEqual(model.message, changed)
            await model.commit()
            let remaining = try await box.count()
            XCTAssertEqual(remaining, 4)
        }
    }

    func testExpiryAndMutationAlsoRevokeOpenAuthorizationBeforeItReturns() async throws {
        for expire in [true, false] {
            let (box, first, _, _) = try await fixture()
            if expire { try await box.store.setExpiry(Date().addingTimeInterval(0.35), id: first) }
            weak var checking: HistoryCleanupModel?
            let model = makeModel(box, authorize: { _ in
                do {
                    if expire {
                        try await Task.sleep(for: .milliseconds(430))
                    } else {
                        let moved = try await box.store.reclassifyAsCredential(id: first)
                        XCTAssertTrue(moved)
                    }
                } catch { XCTFail("Fixture could not update") }
                checking?.checkAccess()
                XCTAssertTrue(checking?.busy == true)
                XCTAssertNil(checking?.preview)
                XCTAssertNil(checking?.review)
                XCTAssertTrue(checking?.selected.isEmpty == true)
                return true
            })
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

    func testRevokedAccessDuringAReviewDeletesNothingAndForgetsEverything() async throws {
        for duringPrompt in [false, true] {
            let (box, _, _, protected) = try await fixture()
            let permit = OSAllocatedUnfairLock(initialState: true)
            var prompts = 0
            var revoked: [CleanupDraft] = []
            let model = makeModel(box, ifCurrent: { permit.withLock { $0 } }, authorize: { _ in
                prompts += 1
                permit.withLock { $0 = false }
                return true
            }, onRevoked: { revoked.append($0) })
            model.filters.scope.query = "  "
            model.filters.scope.types = [.text, .personalInfo]
            await model.load()
            model.select(protected, checked: true)
            model.beginReview()
            model.reviewProtected()
            XCTAssertTrue(model.canCommit)
            let filters = model.filters
            if !duringPrompt { permit.withLock { $0 = false } }
            await model.commit()
            model.checkAccess()
            model.refresh()
            XCTAssertEqual(prompts, duringPrompt ? 1 : 0)
            XCTAssertTrue(model.restricted)
            XCTAssertNil(model.preview)
            XCTAssertNil(model.review)
            XCTAssertNil(model.receipt)
            XCTAssertNil(model.dialog)
            XCTAssertTrue(model.selected.isEmpty)
            XCTAssertEqual(model.selection, CleanupBreakdown([]))
            XCTAssertEqual(model.filters.scope, HistoryCleanupScope())
            XCTAssertEqual(revoked.count, 1)
            XCTAssertEqual(revoked.first?.filters, filters, "the caller can continue with the same filters")
            let remaining = try await box.count()
            XCTAssertEqual(remaining, 3)
        }
    }

    func testConcurrentPinWhileAuthorizingReturnsToResultsWithoutDeleting() async throws {
        let (box, first, _, _) = try await fixture()
        let model = makeModel(box, authorize: { _ in
            (try? await box.store.setPinned(true, id: first)) == true
        })
        await model.load()
        model.beginReview()
        await model.commit()
        XCTAssertNil(model.review)
        XCTAssertNil(model.receipt)
        XCTAssertEqual(model.message, changed)
        await model.load()
        XCTAssertTrue(model.selected.isEmpty)
        XCTAssertEqual(model.preview?.total, 3)
    }

    func testFilterChangeInvalidatesReviewAndBadPeriodsDisableIt() async throws {
        let (box, first, _, _) = try await fixture()
        let model = makeModel(box)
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
            XCTAssertTrue(model.invalidPeriod)
            XCTAssertEqual(model.message, "Enter a whole number from 1 to 5,000.")
            model.beginReview()
            XCTAssertFalse(model.canCommit)
        }
        model.filters.amount = "2"
        await model.load()
        XCTAssertEqual(model.selected, [first])
        XCTAssertNil(model.message)
        XCTAssertFalse(model.invalidPeriod)

        model.filters.period = .range
        model.filters.from = Date()
        model.filters.through = Date(timeIntervalSinceNow: -5 * 86400)
        await model.load()
        XCTAssertNil(model.preview)
        XCTAssertEqual(model.message, "Choose a valid start and end date in order.")
        XCTAssertTrue(model.invalidPeriod)
        model.reset()
        XCTAssertFalse(model.invalidPeriod)
        XCTAssertNil(model.message)
        XCTAssertEqual(model.filters.period, .all)
        await model.load()
        XCTAssertEqual(model.selected, [first])
    }

    func testCloseRevokesFurtherWorkAndForgetsTheQuery() async throws {
        let (box, _, _, _) = try await fixture()
        let model = makeModel(box)
        model.filters.scope.query = "fixture"
        await model.load()
        model.beginReview()
        XCTAssertNotNil(model.review)
        model.close()
        await model.commit()
        await model.load()
        await model.beginUnpinnedReview()
        XCTAssertEqual(model.filters.scope.query, "")
        XCTAssertNil(model.preview)
        XCTAssertNil(model.review)
        XCTAssertNil(model.receipt)
        let remaining = try await box.count()
        XCTAssertEqual(remaining, 3)
    }

    func testCleanupConnectedBeforePanelCreationRebindsWhenPanelIsBuilt() throws {
        let app = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/CopyFrostApp")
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
}
