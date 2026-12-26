// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import GRDB
@testable import CopyFrostCore

/// fix-16 red step, phase 1: the two dedupe defects that are expressible against the CURRENT
/// store API (`insert`, `enforceCapacity`), so they compile and FAIL today, before any new API
/// exists. Both survive to green unchanged (they touch only `insert`, `enforceCapacity`, and the
/// `last_seen_at` column), so the same tests turn green once fix-16 lands.
///   - E4 (`testInsertConflictThrowsAndDestroysNothing`): today `INSERT OR REPLACE` destroys the
///     older same-fingerprint row; fix-16 drops OR REPLACE so a collision throws instead.
///   - E6 (`testEvictionPicksLeastRecentlySeenNotFirstCaptured`): today eviction orders by
///     `captured_at`; fix-16 orders by `last_seen_at`.
final class ClipStoreDedupeRedTests: ClipStoreTestCase {
    private func makeTextItem(_ text: String, hash: Data, pinned: Bool = false, capturedAt: Date = Date()) -> ClipItem {
        let bytes = Data(text.utf8)
        return ClipItem(
            contentRefs: [ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
            primaryType: .text,
            capturedAt: capturedAt,
            pinned: pinned,
            byteSize: bytes.count,
            contentHash: hash,
            encryption: EncryptionMetadata(keyID: crypto.keyID)
        )
    }

    // SECURITY PIN (project rules §6, data loss): no path may destroy a stored row as a side effect
    // of an insert. Today the UNIQUE `content_hash` + `INSERT OR REPLACE` silently deletes the
    // older same-fingerprint row (payloads cascade, pin lost, new UUID) -- a pinned secret
    // re-copied later becomes an unpinned, short-lived row. fix-16 drops OR REPLACE: a collision
    // throws a UNIQUE-constraint DatabaseError and the seeded row stays byte-intact.
    func testInsertConflictThrowsAndDestroysNothing() async throws {
        let hash = Data(repeating: 0xAB, count: 32)
        let first = makeTextItem("original pinned secret", hash: hash, pinned: true)
        try await store.insert(first)

        let second = makeTextItem("a different clip, same fingerprint", hash: hash)
        do {
            try await store.insert(second)
            XCTFail("a second insert on the UNIQUE content_hash must throw, never silently REPLACE the seeded row")
        } catch let error as DatabaseError {
            XCTAssertEqual(error.resultCode, .SQLITE_CONSTRAINT,
                           "a fingerprint collision surfaces as a UNIQUE-constraint error, not a destroy")
        }

        let rows = try await query.recent()
        XCTAssertTrue(rows.contains { $0.id == first.id },
                      "the originally-stored row must survive; OR REPLACE must not have deleted it")
        XCTAssertEqual(rows.first(where: { $0.id == first.id })?.pinned, true,
                       "the surviving row keeps its pin")
        XCTAssertFalse(rows.contains { $0.id == second.id },
                       "the colliding insert stored nothing")
    }

    func testEvictionPicksLeastRecentlySeenNotFirstCaptured() async throws {
        let base = Date(timeIntervalSince1970: 1_750_000_000)
        let first = makeTextItem("first captured", hash: Self.randomHash(), capturedAt: base)
        try await store.insert(first)
        let a = first.id
        let b = try await insertTextItem("middle", capturedAt: base.addingTimeInterval(1))
        let c = try await insertTextItem("last captured", capturedAt: base.addingTimeInterval(2))

        _ = try await store.insertOrBump(first, now: base.addingTimeInterval(100))

        let evicted = try await store.enforceCapacity(maxItems: 2)

        XCTAssertEqual(evicted, [b],
                       "eviction drops the least recently seen row (B), not the bumped first-captured (A)")
        let rows = try await query.recent()
        XCTAssertTrue(rows.contains { $0.id == a }, "the bumped first-captured row survives eviction")
        XCTAssertTrue(rows.contains { $0.id == c })
        XCTAssertFalse(rows.contains { $0.id == b }, "the least recently seen row is the one evicted")
    }
}
