// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import CryptoKit
import GRDB
@testable import CopyFrostCore

/// One record whose signature no longer matches must not take the rest of History with it.
final class DamagedRecordTests: ClipStoreTestCase {
    private let now = Date(timeIntervalSince1970: 1_750_000_000)

    private func add(_ text: String, age: TimeInterval, pinned: Bool = false, expiresAt: Date? = nil) async throws -> UUID {
        try await insertTextItem(text, sourceBundleID: "example.notes", sourceAppName: "Synthetic Notes",
                                 capturedAt: now.addingTimeInterval(-age), expiresAt: expiresAt, pinned: pinned)
    }

    private func damage(_ id: UUID, _ change: String = "source_bundle_id = 'changed'") async throws {
        try await store.dbQueue.write { db in
            try db.execute(sql: "UPDATE items SET \(change) WHERE id = ?", arguments: [id.uuidString])
        }
    }

    private func stored(_ id: UUID) async throws -> String? {
        try await store.dbQueue.read { db in
            try Row.fetchOne(db, sql: "SELECT * FROM items WHERE id = ?", arguments: [id.uuidString])?.debugDescription
        }
    }

    private func page(limit: Int = 500, offset: Int = 0, needle: String = "", filter: PrimaryType? = nil,
                      content: Set<UUID>? = nil) async throws -> HistoryPage {
        try await query.panelPage(limit: limit, offset: offset, filter: filter, needle: needle, contentIDs: content,
                                  order: .display, now: now)
    }

    func testHistoryListsADamagedRecordLastAndShowsNothingOfIt() async throws {
        let bad = try await add("Synthetic-Vault-Value", age: 1, expiresAt: now.addingTimeInterval(60))
        let newer = try await add("north note", age: 2)
        let older = try await add("south note", age: 3)
        try await damage(bad)

        let all = try await page()
        XCTAssertEqual(all.rows.map(\.id), [newer, older, bad])
        XCTAssertEqual(all.rows.map(\.isDamaged), [false, false, true])
        XCTAssertEqual(all.total, 3)
        XCTAssertEqual(try XCTUnwrap(all.rows.last), HistoryRow(damaged: bad), "only the id is used")
        let row = HistoryRow(damaged: bad)
        XCTAssertTrue(row.unreadable && !row.isAvailable && !row.pinned && !row.hasPlainText && !row.isProxy)
        XCTAssertTrue(row.sourceAppName == nil && row.sourceBundleID == nil && row.expiresAt == nil)
        XCTAssertTrue(row.revision == nil && row.quickNumber == nil && row.fileName == nil && row.lastSeenAt == nil)
        XCTAssertEqual(row.byteSize, 0)
        XCTAssertNil(all.nextExpiry, "a forged deadline schedules nothing")
    }

    func testSearchFiltersAndTheMenuShowOnlyValidRecords() async throws {
        let bad = try await add("north damaged", age: 1)
        let good = try await add("north note", age: 2)
        try await damage(bad)

        let entries = try await query.indexableEntries(now: now)
        XCTAssertEqual(entries.map(\.id), [good])
        let eligible = try await query.eligibleIndexIDs([bad, good], now: now)
        XCTAssertEqual(eligible, [good])
        let found = try await page(needle: "north", content: [bad, good])
        XCTAssertEqual(found.rows.map(\.id), [good])
        let typed = try await page(filter: .text)
        XCTAssertEqual(typed.rows.map(\.id), [good])
        let menu = try await query.recent(limit: 9, now: now)
        XCTAssertEqual(menu.map(\.id), [good])
    }

    func testAForgedPinSlotOrRecencyTakesNoPlaceFromAValidRecord() async throws {
        let pin = try await add("pinned note", age: 30, pinned: true)
        let first = try await add("first note", age: 10)
        let second = try await add("second note", age: 20)
        let bad = try await add("damaged", age: 40)
        let slot: Int = try await store.dbQueue.read { db in
            try Int.fetchOne(db, sql: "SELECT pin_slot FROM items WHERE id = ?", arguments: [pin.uuidString]) ?? -1
        }
        XCTAssertGreaterThanOrEqual(slot, 0)
        try await damage(bad, "pinned = 1, pin_slot = \(slot), last_seen_at = 9999999999")

        let all = try await page()
        XCTAssertEqual(all.rows.map(\.id), [pin, first, second, bad])
        XCTAssertEqual(all.rows.map(\.pinned), [true, false, false, false])
        let menu = try await query.recent(limit: 1, now: now)
        XCTAssertEqual(menu.count, 1)
        XCTAssertNotEqual(menu.first?.id, bad)
        try await damage(bad, "pinned = 0, pin_slot = NULL")
        for limit in 1...3 {
            let rows = try await query.recent(limit: limit, now: now)
            XCTAssertEqual(rows.count, limit, "the forged newest record leaves no gap in a short menu")
            XCTAssertFalse(rows.contains { $0.id == bad })
        }
    }

    func testTwoDamagedRecordsKeepTheirPlaceAcrossPages() async throws {
        let bad = [try await add("one", age: 1), try await add("two", age: 2)]
        let good = [try await add("three", age: 3), try await add("four", age: 4)]
        for id in bad { try await damage(id) }
        let expected = good + bad.sorted { $0.uuidString < $1.uuidString }

        var seen: [UUID] = []
        for offset in 0..<4 {
            let part = try await page(limit: 1, offset: offset)
            XCTAssertEqual(part.total, 4)
            seen += part.rows.map(\.id)
        }
        XCTAssertEqual(seen, expected)
        let before = try await page().snapshot
        let deleted = try await store.deleteDamaged(id: bad[0])
        XCTAssertTrue(deleted)
        let after = try await page()
        XCTAssertNotEqual(after.snapshot, before)
        XCTAssertEqual(after.rows.map(\.id), good + [bad[1]])
    }

    func testADamagedRecordIsNeverDelivered() async throws {
        let bad = try await add("damaged", age: 1)
        let good = try await add("still fine", age: 2)
        try await damage(bad)
        let row = try await query.deliveryRow(for: bad, now: now)
        XCTAssertNil(row)
        do {
            _ = try await query.pasteRequest(for: bad, now: now)
            XCTFail("A damaged record must not be delivered")
        } catch StoredPolicy.Failure.invalidMetadata {}
        let request = try await query.pasteRequest(for: good, now: now)
        XCTAssertEqual(request?.plainText, "still fine")
    }

    func testDeleteRemovesOnlyARecordThatStillFailsAndThenTheLimitWorks() async throws {
        let bad = try await add("damaged", age: 1)
        let newer = try await add("newer", age: 2)
        let older = try await add("older", age: 3)
        try await damage(bad)
        do {
            _ = try await store.enforceCapacity(maxItems: 1)
            XCTFail("A forged pin or recency could push out a valid record")
        } catch StoredPolicy.Failure.invalidMetadata {}
        do {
            _ = try await store.planCapacity(maxItems: 1)
            XCTFail("The limit review waits as well")
        } catch StoredPolicy.Failure.invalidMetadata {}

        for id in [newer, UUID()] {
            let refused = try await store.deleteDamaged(id: id)
            XCTAssertFalse(refused, "a valid or missing record never goes this way")
        }
        do {
            _ = try await store.deleteDamaged(id: bad, ifCurrent: Self.validForChecks(2))
            XCTFail("Access revoked before the commit must keep the record")
        } catch is CancellationError {}
        let kept = try await page()
        XCTAssertEqual(kept.rows.map(\.id), [newer, older, bad])

        let deleted = try await store.deleteDamaged(id: bad)
        XCTAssertTrue(deleted)
        let payloads = try await store.dbQueue.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM payloads WHERE item_id = ?", arguments: [bad.uuidString])
        }
        XCTAssertEqual(payloads, 0)
        let removed = try await store.enforceCapacity(maxItems: 1)
        XCTAssertEqual(removed, [older])
    }

    private func limitRefusal(file: StaticString = #filePath, line: UInt = #line) async throws -> Error {
        var refusal: Error?
        do {
            _ = try await store.planCapacity(maxItems: 1)
        } catch {
            refusal = error
        }
        return try XCTUnwrap(refusal, "the limit was not refused", file: file, line: line)
    }

    func testARefusedLimitNamesTheWayOutOnlyWhenADamagedRecordIsTheReason() async throws {
        let bad = try await add("damaged", age: 1)
        _ = try await add("still fine", age: 2)
        try await damage(bad)
        var refusal = try await limitRefusal()
        var remedy = await store.damagedRecordRemedy(for: refusal)
        XCTAssertEqual(remedy, "One record can’t be read. Delete it from History or Clean Up History, then try again.")
        let other = await store.damagedRecordRemedy(for: ClipStore.ClearFailure.historyChanged)
        XCTAssertNil(other, "another failure keeps its own text")

        let second = try await add("damaged too", age: 3)
        try await damage(second)
        refusal = try await limitRefusal()
        remedy = await store.damagedRecordRemedy(for: refusal)
        XCTAssertEqual(remedy, "2 records can’t be read. Delete them from History or Clean Up History, then try again.")

        for id in [bad, second] {
            let deleted = try await store.deleteDamaged(id: id)
            XCTAssertTrue(deleted)
        }
        remedy = await store.damagedRecordRemedy(for: refusal)
        XCTAssertNil(remedy, "nothing is left to delete")
    }

    func testARecordThatCannotBeListedOffersNoRemedyItCannotKeep() async throws {
        let bad = try await add("damaged id", age: 1)
        // The payload rows would hold the old id.
        try await store.dbQueue.write { try $0.execute(sql: "DELETE FROM payloads") }
        try await damage(bad, "id = 'not-an-identifier'")
        let refusal = try await limitRefusal()
        let remedy = await store.damagedRecordRemedy(for: refusal)
        XCTAssertNil(remedy)
    }

    func testARecordThatVerifiesAgainIsNotDeleted() async throws {
        let id = try await add("damaged for a moment", age: 1)
        try await damage(id)
        try await damage(id, "source_bundle_id = 'example.notes'")
        let deleted = try await store.deleteDamaged(id: id)
        XCTAssertFalse(deleted)
        let row = try await stored(id)
        XCTAssertNotNil(row)
    }

    func testReorderPinAndUnpinWorkAndNeverWriteToTheDamagedRecord() async throws {
        let bad = try await add("damaged", age: 1)
        let ids = [try await add("a", age: 2), try await add("b", age: 3), try await add("c", age: 4)]
        try await damage(bad, "pinned = 1, pin_slot = 0")
        let before = try await stored(bad)

        let moved = try await store.move(id: ids[2], to: ids[0], visibleIDs: ids, now: now)
        XCTAssertTrue(moved)
        let named = try await store.move(id: bad, to: ids[0], visibleIDs: [ids[2], ids[0], ids[1], bad], now: now)
        XCTAssertFalse(named, "the damaged record itself has no place to move from")
        let pinned = try await store.setPinned(true, id: ids[1], now: now)
        XCTAssertTrue(pinned)
        let planned = try await store.planUnpin(id: ids[1], maxItems: 1, now: now)
        let plan = try XCTUnwrap(planned)
        XCTAssertEqual(plan.removalCount, 0, "the limit waits until the damaged record is deleted")
        _ = try await store.unpin(confirming: plan, now: now)

        let after = try await stored(bad)
        XCTAssertEqual(after, before)
        let all = try await page()
        XCTAssertEqual(Set(all.rows.map(\.id)), Set(ids + [bad]))
        XCTAssertEqual(all.rows.last?.id, bad)
    }

    func testStoreAndHistoryReportADamagedRecordOnceTogether() async throws {
        let recorder = DecryptFailureSummaryRecorder()
        store.setFailureSink { recorder.record($0) }
        await query.setFailureSink { recorder.record($0) }
        let bad = try await add("damaged", age: 1, expiresAt: now.addingTimeInterval(-60))
        try await damage(bad)
        _ = try await store.purgeExpired(now: now)
        for _ in 0..<2 {
            _ = try await page()
            _ = try await query.recent(now: now)
            _ = try await query.indexableEntries(now: now)
        }
        XCTAssertEqual(recorder.summaries.count, 1)
        XCTAssertEqual(recorder.last?.newRowCount, 1)
        XCTAssertEqual(recorder.last?.itemIDs, [bad])
    }

    func testCleanUpListsADamagedRecordWithoutADateAndDeletesItAfterTheReview() async throws {
        let bad = try await add("damaged", age: 1)
        let good = try await add("north note", age: 2)
        try await damage(bad, "pinned = 1, pin_slot = 7")

        let found = try await store.cleanupPreview(scope: .init(), now: now, ifCurrent: { true })
        XCTAssertEqual(found.records.map(\.id), [good, bad])
        XCTAssertEqual(found.total, 2)
        XCTAssertEqual(found.unpinnedTotal, 1, "its pin is unknown")
        let record = try XCTUnwrap(found.records.last)
        XCTAssertTrue(record.isDamaged && record.unreadable && !record.pinned && !record.isProtected && !record.isProxy)
        XCTAssertTrue(record.capturedAt == nil && record.app == nil && record.file == nil && record.excerpt == nil)
        var filtered = [HistoryCleanupScope(), .init(), .init()]
        filtered[0].types = [.other]
        filtered[1].query = "damaged"
        filtered[2].period = .olderThan(1, .days)
        for scope in filtered {
            let hits = try await store.cleanupPreview(scope: scope, now: now, ifCurrent: { true })
            XCTAssertFalse(hits.records.contains { $0.id == bad }, "nothing of it can match a filter")
        }

        let review = try store.reviewCleanup(preview: found, selectedIDs: [bad], ifCurrent: { true })
        let receipt = try await store.commitCleanup(confirming: review, now: now, ifCurrent: { true })
        XCTAssertEqual(receipt.removedIDs, [bad])
        let left = try await page()
        XCTAssertEqual(left.rows.map(\.id), [good])
    }

    func testCleanUpAsksAgainWhenTheRecordVerifiesAfterTheReview() async throws {
        let id = try await add("damaged for a moment", age: 1)
        try await damage(id)
        let found = try await store.cleanupPreview(scope: .init(), now: now, ifCurrent: { true })
        let review = try store.reviewCleanup(preview: found, selectedIDs: [id], ifCurrent: { true })
        try await damage(id, "source_bundle_id = 'example.notes'")
        do {
            _ = try await store.commitCleanup(confirming: review, now: now, ifCurrent: { true })
            XCTFail("A valid record needs a review of its own")
        } catch ClipStore.ClearFailure.historyChanged {}
        let row = try await stored(id)
        XCTAssertNotNil(row)
    }

    /// A store on disk that holds the given records only, all of them damaged.
    private func damagedStore(_ insert: () async throws -> [UUID]) async throws -> (path: String, ids: [UUID]) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let path = folder.appendingPathComponent("history.sqlite").path
        store = try ClipStore(databasePath: path, crypto: crypto)
        let ids = try await insert()
        for id in ids { try await damage(id) }
        return (path, ids)
    }

    private func assertKeyUnproven(_ path: String, _ box: CryptoBox, line: UInt = #line) {
        XCTAssertThrowsError(try ClipStore(databasePath: path, crypto: box), line: line) {
            guard case StoredPolicy.Failure.unverifiedHistoryKey = $0 else { return XCTFail("\($0)", line: line) }
        }
    }

    func testOnlyDamagedRecordsOpenWhenAPayloadProvesTheKeyAndCanBeDeleted() async throws {
        let (path, ids) = try await damagedStore {
            [try await self.add("pinned", age: 1, pinned: true), try await self.add("kept forever", age: 2)]
        }
        store = try ClipStore(databasePath: path, crypto: crypto)
        query = HistoryQuery(store: store)
        let all = try await page()
        XCTAssertEqual(all.rows, ids.sorted { $0.uuidString < $1.uuidString }.map(HistoryRow.init(damaged:)))
        for id in ids {
            let deleted = try await store.deleteDamaged(id: id)
            XCTAssertTrue(deleted)
        }
        let left = try await page()
        XCTAssertTrue(left.rows.isEmpty)
        XCTAssertNoThrow(try ClipStore(databasePath: path, crypto: crypto))
    }

    func testAFileReferencePayloadProvesTheKeyToo() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        try Data("fixture".utf8).write(to: file)
        addTeardownBlock { try? FileManager.default.removeItem(at: file) }
        let reference = try FileResolver().capture(file)
        let bytes = try reference.encoded()
        let item = ClipItem(
            contentRefs: [ContentRef(uti: PasteboardUTI.fileReference, storage: .inline(bytes), byteSize: bytes.count)],
            primaryType: reference.primaryType, byteSize: bytes.count, contentHash: reference.fingerprint(using: crypto),
            encryption: EncryptionMetadata(keyID: crypto.keyID), fileName: file.lastPathComponent)
        let (path, _) = try await damagedStore {
            try await self.store.insert(item)
            return [item.id]
        }
        store = try ClipStore(databasePath: path, crypto: crypto)
        query = HistoryQuery(store: store)
        let all = try await page()
        XCTAssertEqual(all.rows, [HistoryRow(damaged: item.id)])
    }

    func testOnlyDamagedRecordsStayClosedUnderAnotherKeyEvenWithTheSameKeyID() async throws {
        let (path, _) = try await damagedStore { [try await self.add("one", age: 1, pinned: true)] }
        assertKeyUnproven(path, CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID()))
        assertKeyUnproven(path, CryptoBox(key: SymmetricKey(size: .bits256), keyID: crypto.keyID))
    }

    func testDamagedRecordsWithDamagedPayloadsStayClosed() async throws {
        let (path, ids) = try await damagedStore {
            [try await self.add("one", age: 1), try await self.add("two", age: 2)]
        }
        try await store.dbQueue.write { try $0.execute(sql: "UPDATE payloads SET tag = zeroblob(16)") }
        let box = try XCTUnwrap(crypto)
        assertKeyUnproven(path, box)
        // The policy check comes first, so one valid record still opens the store without its payload.
        try await damage(ids[0], "source_bundle_id = 'example.notes'")
        XCTAssertNoThrow(try ClipStore(databasePath: path, crypto: box))
    }
}
