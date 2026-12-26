// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import GRDB
@testable import CopyFrostCore

/// ui-07: `ClipStore.setExpiry(_:id:)` is one metadata UPDATE that slots into the
/// existing fix-02 expiry machinery with no predicate changes. These cases prove the
/// new boundary takes effect through the SAME gate every other path reads
/// (`notExpiredCondition` via `recent(now:)`, `purgeExpired`'s `< now`), that clearing
/// the TTL (nil = keep forever) makes a row permanent, that shortening it then purging
/// removes the ciphertext by FK cascade, and that pinning still exempts a row from a
/// past-dated `expires_at` end to end. All tests inject a fixed `now`; nothing depends
/// on the wall clock.
final class ClipStoreExpiryTests: ClipStoreTestCase {
    private let now = Date(timeIntervalSince1970: 1_750_000_000)

    // 1. Setting a future boundary on a no-TTL row moves the gate: the row is visible at
    // `now`, hidden one second past the new boundary. The query gate reads the new value.
    func testSetExpiryFutureMovesTheBoundary() async throws {
        let id = try await insertTextItem("expiring soon", expiresAt: nil)
        let beforeSet = try await query.recent(now: now).map(\.id)
        XCTAssertEqual(beforeSet, [id], "precondition: visible with no TTL")

        try await store.setExpiry(now.addingTimeInterval(3600), id: id, now: now)

        let beforeBoundary = try await query.recent(now: now).map(\.id)
        XCTAssertEqual(beforeBoundary, [id], "still visible before the boundary")
        let pastBoundary = try await query.recent(now: now.addingTimeInterval(3601)).map(\.id)
        XCTAssertFalse(pastBoundary.contains(id), "hidden one second past the new boundary (the gate reads the new value)")
    }

    // 2. Clearing the TTL (nil) makes a row permanent: visible far past its old boundary,
    // and purgeExpired leaves it (a NULL expires_at is never purgeable).
    func testSetExpiryNilMakesRowPermanent() async throws {
        let id = try await insertTextItem("was expiring", expiresAt: now.addingTimeInterval(60))

        try await store.setExpiry(nil, id: id, now: now)

        let farFuture = now.addingTimeInterval(10 * 86_400)
        let visibleFarFuture = try await query.recent(now: farFuture).map(\.id)
        XCTAssertEqual(visibleFarFuture, [id], "a cleared TTL keeps the row visible far past the old boundary")
        let purged = try await store.purgeExpired(now: farFuture)
        XCTAssertFalse(purged.contains(id), "a NULL expires_at row is never purged")
        let remaining = try await store.dbQueue.read { db in
            try String.fetchAll(db, sql: "SELECT id FROM items").compactMap(UUID.init(uuidString:))
        }
        XCTAssertTrue(remaining.contains(id), "the row survives the purge")
    }

    // 3. Shortening the TTL into the past, then purging past that boundary, deletes the
    // row AND its payload ciphertext (FK cascade), and reports the id for index pruning.
    func testSetExpiryThenPurgeDeletesCiphertext() async throws {
        let id = try await insertTextItem("doomed", expiresAt: now.addingTimeInterval(86_400))

        try await store.setExpiry(now.addingTimeInterval(-60), id: id, now: now)
        let purged = try await store.purgeExpired(now: now)

        XCTAssertEqual(purged, [id], "purge reports exactly the now-expired id (for search-index pruning)")
        let itemCount = try await store.dbQueue.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM items WHERE id = ?", arguments: [id.uuidString]) ?? -1
        }
        XCTAssertEqual(itemCount, 0, "the item row is gone")
        let payloadCount = try await store.dbQueue.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM payloads WHERE item_id = ?", arguments: [id.uuidString]) ?? -1
        }
        XCTAssertEqual(payloadCount, 0, "the FK cascade removed the ciphertext with the row")
    }

    // 4. A pinned row stays visible and unpurged even with a past-dated expires_at set via
    // the API: the pin exemption (pinning means "keep past TTL") holds end to end.
    func testSetExpiryOnPinnedRowStaysVisible() async throws {
        let id = try await insertTextItem("pinned past TTL", expiresAt: nil, pinned: true)

        try await store.setExpiry(now.addingTimeInterval(-60), id: id, now: now)

        let stillVisible = try await query.recent(now: now).map(\.id)
        XCTAssertEqual(stillVisible, [id], "a pinned row survives a past-dated TTL by the existing predicate")
        let purged = try await store.purgeExpired(now: now)
        XCTAssertFalse(purged.contains(id), "purge spares a pinned row regardless of its expires_at")
        let remaining = try await store.dbQueue.read { db in
            try String.fetchAll(db, sql: "SELECT id FROM items").compactMap(UUID.init(uuidString:))
        }
        XCTAssertEqual(remaining, [id], "the pinned row is still in the store after the purge")
    }

    func testExpiredRowCannotBePinnedOrMadePermanent() async throws {
        let id = try await insertTextItem("overdue fixture", expiresAt: now.addingTimeInterval(-1))
        let pinned = try await store.setPinned(true, id: id, now: now)
        let extended = try await store.setExpiry(nil, id: id, now: now)
        XCTAssertFalse(pinned)
        XCTAssertFalse(extended)
        let deleted = try await store.purgeExpired(now: now)
        XCTAssertEqual(deleted, [id])
        let missing = try await store.delete(id: id)
        XCTAssertFalse(missing)
    }

    func testUnpinRestoresDeadlineAndNextExpiryIgnoresPins() async throws {
        let past = now.addingTimeInterval(-10)
        let future = now.addingTimeInterval(10)
        let id = try await insertTextItem("retained", expiresAt: past, pinned: true)
        try await insertTextItem("future", expiresAt: future)
        let next = try await query.nextExpiry()
        XCTAssertEqual(next, future)
        let unpinned = try await store.setPinned(false, id: id, now: now)
        XCTAssertTrue(unpinned)
        let overdue = try await query.nextExpiry()
        XCTAssertEqual(overdue, past)
        let rows = try await query.recent(now: now)
        XCTAssertEqual(rows.count, 1)
        let removed = try await store.purgeExpired(now: now)
        XCTAssertEqual(removed, [id])
    }

    func testMalformedCapacityNeverPrunesAndClearReportsOnlyUnpinned() async throws {
        let kept = try await insertTextItem("pinned", pinned: true)
        let removed = try await insertTextItem("ordinary")
        for limit in [0, -1, Int.min] {
            let ids = try await store.enforceCapacity(maxItems: limit)
            XCTAssertTrue(ids.isEmpty)
        }
        let ids = try await store.deleteAll(preservePinned: true)
        XCTAssertEqual(ids, [removed])
        let remaining = try await query.recent()
        XCTAssertEqual(remaining.map(\.id), [kept])
    }

    func testForgedUnpinOnNewerRowCannotEvictOlderValidRow() async throws {
        let first = try await insertTextItem("ordinary", capturedAt: now)
        let pinned = try await insertTextItem("pinned", capturedAt: now.addingTimeInterval(1), pinned: true)
        try await store.dbQueue.write { db in
            try db.execute(sql: "UPDATE items SET pinned = 0 WHERE id = ?", arguments: [pinned.uuidString])
        }
        do {
            _ = try await store.enforceCapacity(maxItems: 1)
            XCTFail("All candidates must authenticate before capacity evicts any row")
        } catch StoredPolicy.Failure.invalidMetadata {}
        let ids = try await store.dbQueue.read { db in try String.fetchAll(db, sql: "SELECT id FROM items") }
        XCTAssertEqual(Set(ids), [first.uuidString, pinned.uuidString])
        let request = try await query.pasteRequest(for: first)
        XCTAssertEqual(request?.plainText, "ordinary")
    }

    func testADamagedRecordIsReportedAndDoesNotKeepOtherExpiredRecordsOnDisk() async throws {
        let recorder = DecryptFailureSummaryRecorder()
        store.setFailureSink { recorder.record($0) }
        let past = now.addingTimeInterval(-60)
        let expired = [try await insertTextItem("Synthetic-Vault-Value", primaryType: .credential, expiresAt: past),
                       try await insertTextItem("old note", expiresAt: past)]
        let damaged = try await insertTextItem("damaged", expiresAt: past.addingTimeInterval(-60))
        let forged = try await insertTextItem("keep me", expiresAt: now.addingTimeInterval(3_600))
        let later = now.addingTimeInterval(60)
        let live = try await insertTextItem("still wanted", expiresAt: later)
        try await store.dbQueue.write { db in
            try db.execute(sql: "UPDATE items SET source_bundle_id = 'changed' WHERE id = ?", arguments: [damaged.uuidString])
            try db.execute(sql: "UPDATE items SET expires_at = 1 WHERE id = ?", arguments: [forged.uuidString])
        }

        let purged = try await store.purgeExpired(now: now)
        XCTAssertEqual(Set(purged), Set(expired))
        let left = try await store.dbQueue.read { db in
            try Set(String.fetchAll(db, sql: "SELECT item_id FROM payloads"))
        }
        XCTAssertEqual(left, Set([damaged, forged, live].map(\.uuidString)), "a forged deadline deletes nothing")
        XCTAssertEqual(recorder.summaries.count, 1)
        XCTAssertEqual(recorder.last?.newRowCount, 2)
        XCTAssertEqual(recorder.last?.perClass, [.authFailure: 2])
        XCTAssertEqual(Set(recorder.last?.itemIDs ?? []), [damaged, forged])

        let again = try await store.purgeExpired(now: now)
        XCTAssertEqual(again, [])
        XCTAssertEqual(recorder.summaries.count, 1, "reported once per session")
        let next = try await query.nextExpiry()
        XCTAssertEqual(next, later, "the timer still waits for the next valid deadline")
    }

    func testTamperedPolicyBlocksRestoreIndexAndDestructiveMaintenance() async throws {
        let id = try await insertTextItem("private fixture", primaryType: .credential, expiresAt: now, pinned: true)
        try await store.dbQueue.write { db in
            try db.execute(sql: "UPDATE items SET primary_type = 'text', pinned = 0 WHERE id = ?", arguments: [id.uuidString])
        }
        do {
            _ = try await query.pasteRequest(for: id, now: now)
            XCTFail("Policy mismatch must block restore")
        } catch StoredPolicy.Failure.invalidMetadata {}
        let indexed = try await query.indexableEntries(now: now)
        XCTAssertTrue(indexed.isEmpty, "Policy mismatch must block indexing")
        let purged = try await store.purgeExpired(now: now.addingTimeInterval(1))
        XCTAssertEqual(purged, [], "A forged unpin cannot trigger deletion")
        let payloads = try await store.dbQueue.read { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM payloads") }
        XCTAssertEqual(payloads, 1)
    }
}
