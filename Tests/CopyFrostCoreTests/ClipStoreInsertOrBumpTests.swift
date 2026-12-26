// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import CryptoKit
import GRDB
@testable import CopyFrostCore

/// fix-16 red step, phase 2 (store level): the `insertOrBump(_:now:)` contract that replaces the
/// newest-row-only `recentHash` check, `touchLastSeen`, and `INSERT OR REPLACE`. A live twin is
/// bumped in place (identity, pin, payloads kept; TTL refreshed); an expired-unpinned twin is
/// purged and its id reported; no twin inserts fresh. Every expiry case injects `now`; every
/// fingerprint is a fixed byte literal so nothing depends on wall time or ordering flakiness.
///
/// These reference the not-yet-existing `insertOrBump` / `InsertOutcome`, so they are compile-red
/// until the green step lands them; that missing-symbol compile failure IS the red for the API.
final class ClipStoreInsertOrBumpTests: ClipStoreTestCase {
    private func makeItem(
        _ text: String,
        hash: Data,
        primaryType: PrimaryType = .text,
        pinned: Bool = false,
        capturedAt: Date = Date(),
        expiresAt: Date? = nil,
        charCount: Int? = nil,
        maskHead: String? = nil,
        maskTail: String? = nil
    ) -> ClipItem {
        let bytes = Data(text.utf8)
        return ClipItem(
            contentRefs: [ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
            primaryType: primaryType,
            capturedAt: capturedAt,
            expiresAt: expiresAt,
            pinned: pinned,
            byteSize: bytes.count,
            contentHash: hash,
            encryption: EncryptionMetadata(keyID: crypto.keyID),
            charCount: charCount,
            maskHead: maskHead,
            maskTail: maskTail
        )
    }

    private struct MissingRow: Error {}

    // Throws (rather than returning nil) when the row is absent, so callers read the tuple directly
    // and never nest an `await` inside an XCTUnwrap autoclosure.
    private func rawRow(_ id: UUID) async throws -> (capturedAt: Double, lastSeenAt: Double, expiresAt: Double?, pinned: Bool) {
        try await store.dbQueue.read { db in
            guard let r = try Row.fetchOne(
                db,
                sql: "SELECT captured_at, last_seen_at, expires_at, pinned FROM items WHERE id = ?",
                arguments: [id.uuidString]
            ) else { throw MissingRow() }
            return (r["captured_at"], r["last_seen_at"], r["expires_at"], r["pinned"])
        }
    }

    private func ciphertext(_ id: UUID, uti: String) async throws -> Data? {
        try await store.dbQueue.read { db in
            try Data.fetchOne(db, sql: "SELECT ciphertext FROM payloads WHERE item_id = ? AND uti = ?",
                              arguments: [id.uuidString, uti])
        }
    }

    private func idsWithHash(_ hash: Data) async throws -> [String] {
        try await store.dbQueue.read { db in
            try String.fetchAll(db, sql: "SELECT id FROM items WHERE content_hash = ?", arguments: [hash])
        }
    }

    /// Every column B lists as NOT-touched by a bump. Compared before/after so the whole
    /// immutable set is pinned in one equality, not column by column.
    private struct ImmutableColumns: Equatable, Sendable {
        let capturedAt: Double
        let pinned: Bool
        let primaryType: String
        let redacted: Bool
        let labelsJSON: String
        let sourceBundleID: String?
        let sourceAppName: String?
        let byteSize: Int
        let contentHash: Data
        let keyID: String
        let fileName: String?
    }

    private func immutableColumns(_ id: UUID) async throws -> ImmutableColumns {
        try await store.dbQueue.read { db in
            guard let r = try Row.fetchOne(db, sql: """
                SELECT captured_at, pinned, primary_type, redacted, labels_json, source_bundle_id,
                       source_app_name, byte_size, content_hash, key_id, file_name
                  FROM items WHERE id = ?
                """, arguments: [id.uuidString]) else { throw MissingRow() }
            return ImmutableColumns(
                capturedAt: r["captured_at"], pinned: r["pinned"], primaryType: r["primary_type"],
                redacted: r["redacted"], labelsJSON: r["labels_json"], sourceBundleID: r["source_bundle_id"],
                sourceAppName: r["source_app_name"], byteSize: r["byte_size"], contentHash: r["content_hash"],
                keyID: r["key_id"], fileName: r["file_name"]
            )
        }
    }

    private func indexExists(_ name: String, in store: ClipStore) async throws -> Bool {
        try await store.dbQueue.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM sqlite_master WHERE type = 'index' AND name = ?",
                             arguments: [name]) ?? 0
        } == 1
    }

    /// Writes a database recorded at migration v5 (the exact pre-fix-16 state: every column present,
    /// only the fix-16 last_seen_at index missing). Mirrors the real v1-v5 bodies so an opened
    /// `ClipStore` sees v1-v5 applied and runs only v6 in place.
    private static func seedV5Database(at path: String) throws {
        let old = try DatabaseQueue(path: path)
        var seed = DatabaseMigrator()
        seed.registerMigration("v1") { db in
            try db.create(table: "items") { t in
                t.column("id", .text).primaryKey()
                t.column("captured_at", .double).notNull()
                t.column("last_seen_at", .double).notNull()
                t.column("expires_at", .double)
                t.column("primary_type", .text).notNull()
                t.column("source_bundle_id", .text)
                t.column("source_app_name", .text)
                t.column("source_device", .text).notNull()
                t.column("pinned", .boolean).notNull().defaults(to: false)
                t.column("redacted", .boolean).notNull().defaults(to: false)
                t.column("byte_size", .integer).notNull()
                t.column("content_hash", .blob).notNull().unique()
                t.column("labels_json", .text).notNull()
                t.column("key_id", .text).notNull()
                t.column("cloud_state", .text).notNull()
            }
            try db.create(table: "payloads") { t in
                t.column("item_id", .text).notNull().references("items", onDelete: .cascade)
                t.column("uti", .text).notNull()
                t.column("byte_size", .integer).notNull()
                t.column("ciphertext", .blob)
                t.column("blob_path", .text)
                t.column("nonce", .blob)
                t.column("tag", .blob)
                t.check(sql: "(ciphertext IS NOT NULL AND nonce IS NOT NULL AND tag IS NOT NULL) OR (blob_path IS NOT NULL)")
                t.primaryKey(["item_id", "uti"])
            }
            try db.create(index: "items_captured_at_idx", on: "items", columns: ["captured_at"])
            try db.create(index: "items_pinned_idx", on: "items", columns: ["pinned"])
        }
        seed.registerMigration("v2") { db in
            try db.alter(table: "items") { $0.add(column: "file_name", .text) }
        }
        seed.registerMigration("v3") { db in
            try db.create(table: "app_log") { t in
                t.column("id", .text).primaryKey()
                t.column("timestamp", .double).notNull()
                t.column("level", .text).notNull()
                t.column("category", .text).notNull()
                t.column("source", .text).notNull()
                t.column("kind", .text)
                t.column("action", .text)
                t.column("notice_id", .text)
                t.column("message", .text).notNull()
            }
            try db.create(index: "app_log_timestamp_idx", on: "app_log", columns: ["timestamp"])
        }
        seed.registerMigration("v4") { db in
            try db.alter(table: "items") { $0.add(column: "char_count", .integer) }
        }
        seed.registerMigration("v5") { db in
            try db.alter(table: "items") { t in
                t.add(column: "mask_head", .text)
                t.add(column: "mask_tail", .text)
            }
        }
        try seed.migrate(old)
    }

    // E1. SECURITY PIN (CLAUDE.md §6, data loss): a pinned secret silently unpinned by an ordinary
    // re-copy is the violation fix-16 exists for. A bump keeps the UUID, the pin, and the payload
    // ciphertext byte-for-byte, preserves the protected deadline and advances last_seen.
    func testBumpKeepsUUIDPinPayloadsAndEarlierProtectedTTL() async throws {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let hash = Data(repeating: 0x11, count: 32)
        let seed = makeItem("license-key-payload", hash: hash, primaryType: .credential, pinned: true,
                            capturedAt: now.addingTimeInterval(-1000), expiresAt: now.addingTimeInterval(100))
        try await store.insert(seed)
        let sealedBefore = try await ciphertext(seed.id, uti: PasteboardUTI.utf8PlainText)
        XCTAssertNotNil(sealedBefore, "precondition: the seed has a sealed payload")

        let freshExpiry = now.addingTimeInterval(3600)
        let recopy = makeItem("license-key-payload", hash: hash, primaryType: .credential, pinned: false,
                              capturedAt: now, expiresAt: freshExpiry, charCount: 19)
        let outcome = try await store.insertOrBump(recopy, now: now)

        XCTAssertEqual(outcome, .bumped)
        let ids = try await idsWithHash(hash)
        XCTAssertEqual(ids, [seed.id.uuidString], "the bump keeps the original row; no second row is created")
        let row = try await rawRow(seed.id)
        XCTAssertEqual(row.pinned, true, "SECURITY PIN: a bumped pinned secret stays pinned")
        XCTAssertEqual(try XCTUnwrap(row.expiresAt), now.addingTimeInterval(100).timeIntervalSince1970, accuracy: 0.001)
        XCTAssertEqual(row.lastSeenAt, now.timeIntervalSince1970, accuracy: 0.001,
                       "last_seen_at advances to the injected now")
        XCTAssertEqual(row.capturedAt, now.addingTimeInterval(-1000).timeIntervalSince1970, accuracy: 0.001,
                       "captured_at is immutable: the first-copy fact is preserved")
        let sealedAfter = try await ciphertext(seed.id, uti: PasteboardUTI.utf8PlainText)
        XCTAssertEqual(sealedAfter, sealedBefore,
                       "the payload ciphertext is byte-identical: the bump never re-seals (a re-seal draws a fresh nonce)")
    }

    // E2. SECURITY PIN: a pin is the "keep past TTL" override, so a pinned row whose expires_at is in
    // the past still takes the bump arm, never the expired-unpinned purge arm.
    func testPinnedRowPastExpiryBumpsNotReplaced() async throws {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let hash = Data(repeating: 0x22, count: 32)
        let seed = makeItem("pinned but past ttl", hash: hash, pinned: true,
                            capturedAt: now.addingTimeInterval(-1000), expiresAt: now.addingTimeInterval(-500))
        try await store.insert(seed)

        let recopy = makeItem("pinned but past ttl", hash: hash, pinned: false,
                              capturedAt: now, expiresAt: now.addingTimeInterval(60))
        let outcome = try await store.insertOrBump(recopy, now: now)

        XCTAssertEqual(outcome, .bumped, "a pinned past-expiry twin bumps; the pin overrides expiry")
        let ids = try await idsWithHash(hash)
        XCTAssertEqual(ids, [seed.id.uuidString], "the pinned row is kept, not purged-and-replaced")
        let row = try await rawRow(seed.id)
        XCTAssertEqual(row.pinned, true)
    }

    // E3. SECURITY PIN: defect 2 silently lost the only copy of a re-copied credential. An expired
    // unpinned twin is purged (ciphertext included) and the fresh copy stored; the twin id is
    // reported so the caller can drop it from the search index.
    func testExpiredUnpinnedTwinPurgedAndFreshRowInserted() async throws {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let hash = Data(repeating: 0x33, count: 32)
        let seed = makeItem("expired secret", hash: hash, primaryType: .credential, pinned: false,
                            capturedAt: now.addingTimeInterval(-1000), expiresAt: now.addingTimeInterval(-1))
        try await store.insert(seed)

        let recopy = makeItem("expired secret", hash: hash, primaryType: .credential, pinned: false,
                              capturedAt: now, expiresAt: now.addingTimeInterval(60))
        let outcome = try await store.insertOrBump(recopy, now: now)

        XCTAssertEqual(outcome, .inserted(purgedExpiredTwin: seed.id),
                       "the expired twin id is reported so it can be forwarded to the search index")
        let ids = try await idsWithHash(hash)
        XCTAssertEqual(ids, [recopy.id.uuidString], "the dead twin is gone; only the fresh row remains under this fingerprint")
        let seedPayload = try await ciphertext(seed.id, uti: PasteboardUTI.utf8PlainText)
        XCTAssertNil(seedPayload, "the expired twin's ciphertext is destroyed with its row")
        let fresh = try await rawRow(recopy.id)
        XCTAssertEqual(try XCTUnwrap(fresh.expiresAt), now.addingTimeInterval(60).timeIntervalSince1970, accuracy: 0.001,
                       "the fresh row carries the re-copy's TTL")
    }

    // E5. A bumped row surfaces first in recent() (fix-16 C's last_seen_at ordering).
    func testBumpedRowSurfacesFirstInRecent() async throws {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let olderHash = Data(repeating: 0x44, count: 32)
        let older = makeItem("older", hash: olderHash, capturedAt: now)
        let newer = makeItem("newer", hash: Data(repeating: 0x45, count: 32), capturedAt: now.addingTimeInterval(1))
        try await store.insert(older)
        try await store.insert(newer)
        let before = try await query.recent(now: now.addingTimeInterval(100))
        XCTAssertEqual(before.first?.id, newer.id, "precondition: without a bump, the later capture sorts first")

        let recopy = makeItem("older", hash: olderHash, capturedAt: now.addingTimeInterval(2))
        let outcome = try await store.insertOrBump(recopy, now: now.addingTimeInterval(10))
        XCTAssertEqual(outcome, .bumped)

        let after = try await query.recent(now: now.addingTimeInterval(100))
        XCTAssertEqual(after.first?.id, older.id,
                       "the bumped row is now the most recently seen, so recent() returns it first")
    }

    // E7a. feature-17 R3.1 (migrated from ClipStoreMaskFragmentsTests' touchLastSeen tests): a bump
    // refreshes char_count/mask_head/mask_tail from the incoming re-copy's values.
    func testBumpRefreshesMaskColumnsFromCurrentStyle() async throws {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let hash = Data(repeating: 0x55, count: 32)
        let seed = makeItem("1234567890123456", hash: hash, primaryType: .credential, capturedAt: now)
        try await store.insert(seed)

        let recopy = makeItem("1234567890123456", hash: hash, primaryType: .credential,
                              capturedAt: now, charCount: 16, maskHead: "1234", maskTail: "3456")
        let outcome = try await store.insertOrBump(recopy, now: now)
        XCTAssertEqual(outcome, .bumped)

        let row = try await query.recent(now: now).first(where: { $0.id == seed.id })
        XCTAssertEqual(row?.charCount, 16)
        XCTAssertEqual(row?.maskHead, "1234")
        XCTAssertEqual(row?.maskTail, "3456")
    }

    // E7b. SECURITY-adjacent (feature-17 R3.1 purge-by-bump): a hideAll re-copy passes nil fragments,
    // which must NULL any previously stored plaintext fragment, not leave it at rest.
    func testBumpUnderHideAllNullsStoredFragments() async throws {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let hash = Data(repeating: 0x56, count: 32)
        let seed = makeItem("1234567890123456", hash: hash, primaryType: .credential,
                            capturedAt: now, charCount: 16, maskHead: "1234", maskTail: "3456")
        try await store.insert(seed)
        let before = try await rawMaskColumns(for: seed.id)
        XCTAssertNotNil(before.head, "precondition: a fragment is stored")

        let recopy = makeItem("1234567890123456", hash: hash, primaryType: .credential,
                              capturedAt: now, charCount: 16, maskHead: nil, maskTail: nil)
        let outcome = try await store.insertOrBump(recopy, now: now)
        XCTAssertEqual(outcome, .bumped)

        let after = try await rawMaskColumns(for: seed.id)
        XCTAssertNil(after.head, "a hideAll-styled bump NULLs the stored fragment (purge-by-bump)")
        XCTAssertNil(after.tail)
    }

    // E8. fix-16 B decided semantics: a re-copy is a fresh capture event that keeps identity but
    // carries the category TTL, so it overwrites a per-row custom TTL set via ui-07 setExpiry.
    // Pinning this makes any future "preserve custom TTL on bump" a deliberate change.
    func testBumpOverwritesPerRowCustomTTL() async throws {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let hash = Data(repeating: 0x66, count: 32)
        let seed = makeItem("custom ttl row", hash: hash, capturedAt: now, expiresAt: now.addingTimeInterval(60))
        try await store.insert(seed)
        try await store.setExpiry(now.addingTimeInterval(999_999), id: seed.id, now: now)

        let categoryExpiry = now.addingTimeInterval(120)
        let recopy = makeItem("custom ttl row", hash: hash, capturedAt: now, expiresAt: categoryExpiry)
        let outcome = try await store.insertOrBump(recopy, now: now)
        XCTAssertEqual(outcome, .bumped)

        let row = try await rawRow(seed.id)
        XCTAssertEqual(try XCTUnwrap(row.expiresAt), categoryExpiry.timeIntervalSince1970, accuracy: 0.001,
                       "the bump overwrites the per-row custom TTL with the incoming capture's TTL")
    }

    // E9. fix-16 C invariant: last_seen_at >= captured_at across both insert and bump.
    func testLastSeenNeverPrecedesCaptured() async throws {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let hash = Data(repeating: 0x77, count: 32)
        let seed = makeItem("invariant row", hash: hash, capturedAt: now)
        try await store.insert(seed)
        let afterInsert = try await rawRow(seed.id)
        XCTAssertGreaterThanOrEqual(afterInsert.lastSeenAt, afterInsert.capturedAt,
                                    "on insert, last_seen_at == captured_at (never before)")

        let recopy = makeItem("invariant row", hash: hash, capturedAt: now)
        _ = try await store.insertOrBump(recopy, now: now.addingTimeInterval(50))
        let afterBump = try await rawRow(seed.id)
        XCTAssertGreaterThanOrEqual(afterBump.lastSeenAt, afterBump.capturedAt,
                                    "a bump only moves last_seen_at forward, never before captured_at")
        XCTAssertEqual(afterBump.capturedAt, now.timeIntervalSince1970, accuracy: 0.001,
                       "captured_at stays immutable across the bump")
    }

    // MARK: - Liveness matrix at the twin branch (completes E1/E2/E3)

    // COVERAGE (liveness): a no-TTL category means expires_at IS NULL, which notExpiredCondition
    // treats as live, so an unpinned NULL-expiry twin bumps in place.
    func testUnpinnedTwinWithNoExpiryBumps() async throws {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let hash = Data(repeating: 0xC1, count: 32)
        let seed = makeItem("no ttl row", hash: hash, pinned: false,
                            capturedAt: now.addingTimeInterval(-100), expiresAt: nil)
        try await store.insert(seed)

        let outcome = try await store.insertOrBump(
            makeItem("no ttl row", hash: hash, capturedAt: now, expiresAt: nil), now: now)
        XCTAssertEqual(outcome, .bumped, "a NULL-expiry (no-TTL category) unpinned twin is live and bumps")
        let ids = try await idsWithHash(hash)
        XCTAssertEqual(ids, [seed.id.uuidString], "the row is kept, not purged")
    }

    // COVERAGE (liveness boundary, live side): notExpiredCondition is `expires_at >= now`, so a
    // twin whose expiry lands EXACTLY on `now` is still live and bumps. Pins the `>=`, not `>`, edge.
    func testUnpinnedTwinAtExactExpiryBoundaryBumps() async throws {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let hash = Data(repeating: 0xC2, count: 32)
        let seed = makeItem("boundary row", hash: hash, pinned: false,
                            capturedAt: now.addingTimeInterval(-100), expiresAt: now)   // expires_at == now
        try await store.insert(seed)

        let outcome = try await store.insertOrBump(
            makeItem("boundary row", hash: hash, capturedAt: now, expiresAt: now.addingTimeInterval(60)), now: now)
        XCTAssertEqual(outcome, .bumped, "expires_at == now is live (>= now), so the twin bumps rather than being purged")
        let ids = try await idsWithHash(hash)
        XCTAssertEqual(ids, [seed.id.uuidString])
    }

    // COVERAGE (liveness boundary, expired side): half a second past expiry is dead, so an unpinned
    // twin just over its TTL is purged and replaced. With the exact-boundary test above this brackets
    // the strict `< now` / `>= now` split (E3 only proves the clearly-expired case).
    func testUnpinnedTwinJustPastExpiryIsPurged() async throws {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let hash = Data(repeating: 0xC3, count: 32)
        let seed = makeItem("just past ttl", hash: hash, pinned: false,
                            capturedAt: now.addingTimeInterval(-100), expiresAt: now.addingTimeInterval(-0.5))
        try await store.insert(seed)

        let recopy = makeItem("just past ttl", hash: hash, capturedAt: now, expiresAt: now.addingTimeInterval(60))
        let outcome = try await store.insertOrBump(recopy, now: now)
        XCTAssertEqual(outcome, .inserted(purgedExpiredTwin: seed.id),
                       "a twin just past expiry is purged, not bumped")
        let ids = try await idsWithHash(hash)
        XCTAssertEqual(ids, [recopy.id.uuidString])
    }

    // MARK: - Expired-twin purge scoping and the forwarded id

    // COVERAGE (the purgedExpiredTwin id feeds SearchIndex.remove; a wrong id ghosts decrypted text):
    // insertOrBump deletes ONLY the twin, never other expired rows that happen to sit in the table,
    // and reports exactly the twin's id. An unrelated expired-unpinned row survives (the general
    // purgeExpired cadence handles those, not the dedupe transaction).
    func testExpiredTwinPurgeIsScopedToTheTwinOnly() async throws {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let twinHash = Data(repeating: 0x91, count: 32)
        let otherHash = Data(repeating: 0x92, count: 32)
        let twin = makeItem("expired twin", hash: twinHash, pinned: false,
                            capturedAt: now.addingTimeInterval(-1000), expiresAt: now.addingTimeInterval(-1))
        let other = makeItem("unrelated expired", hash: otherHash, pinned: false,
                             capturedAt: now.addingTimeInterval(-1000), expiresAt: now.addingTimeInterval(-1))
        try await store.insert(twin)
        try await store.insert(other)

        let recopy = makeItem("expired twin", hash: twinHash, pinned: false,
                              capturedAt: now, expiresAt: now.addingTimeInterval(60))
        let outcome = try await store.insertOrBump(recopy, now: now)

        XCTAssertEqual(outcome, .inserted(purgedExpiredTwin: twin.id),
                       "the reported purged id is exactly the twin's id (it forwards to SearchIndex.remove)")
        let twinIDs = try await idsWithHash(twinHash)
        XCTAssertEqual(twinIDs, [recopy.id.uuidString], "the twin is gone; the fresh row remains")
        let otherIDs = try await idsWithHash(otherHash)
        XCTAssertEqual(otherIDs, [other.id.uuidString],
                       "an unrelated expired row is not collateral: insertOrBump deletes only the twin")
    }

    // MARK: - Full bump-immutability sweep (B's NOT-touched column list)

    // COVERAGE (E1 pins UUID/pin/ciphertext; this pins the WHOLE NOT-touched set from B). The re-copy
    // differs on every immutable column, yet a bump must ignore all of it and touch only
    // last_seen_at/expires_at/mask columns.
    func testBumpLeavesEveryImmutableColumnUntouched() async throws {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let hash = Data(repeating: 0x88, count: 32)
        let bytes = Data("stable payload bytes".utf8)
        let seed = ClipItem(
            contentRefs: [ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
            primaryType: .credential,
            sourceBundleID: "seed.bundle.id",
            sourceAppName: "SeedApp",
            capturedAt: now.addingTimeInterval(-1000),
            expiresAt: now.addingTimeInterval(30),
            pinned: true,
            redacted: true,
            byteSize: 4242,                                   // sentinel, independent of the payload length
            contentHash: hash,
            classifierLabels: [.apiKey],
            encryption: EncryptionMetadata(keyID: UUID()),
            fileName: "Seed.txt"
        )
        try await store.insert(seed)
        let before = try await immutableColumns(seed.id)
        let sealedBefore = try await ciphertext(seed.id, uti: PasteboardUTI.utf8PlainText)

        let recopy = ClipItem(
            contentRefs: [ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
            primaryType: .text,
            sourceBundleID: "other.bundle.id",
            sourceAppName: "OtherApp",
            capturedAt: now,
            expiresAt: now.addingTimeInterval(3600),
            pinned: false,
            redacted: false,
            byteSize: 9999,
            contentHash: hash,
            classifierLabels: [],
            encryption: EncryptionMetadata(keyID: UUID()),    // a different key id
            fileName: "Other.txt"
        )
        let outcome = try await store.insertOrBump(recopy, now: now)
        XCTAssertEqual(outcome, .bumped, "the pinned twin is live, so the re-copy bumps it")

        let after = try await immutableColumns(seed.id)
        XCTAssertEqual(after, before,
                       "id, captured_at, pinned, primary_type, redacted, labels_json, source_*, byte_size, content_hash, key_id, file_name all survive the bump")
        let sealedAfter = try await ciphertext(seed.id, uti: PasteboardUTI.utf8PlainText)
        XCTAssertEqual(sealedAfter, sealedBefore, "the payload ciphertext is byte-identical: a bump never re-seals")
    }

    // MARK: - Amnesty at the store level (byte-identity, not just row count)

    // COVERAGE (E14 pins amnesty at the coordinator; this pins the seeded row is left BYTE-IDENTICAL,
    // not merely un-bumped). A v1 seed (MAC over the raw concatenation) and the v2 re-copy (MAC over
    // the framed input) differ, so insertOrBump sees no twin, inserts a fresh row, and never touches
    // the pre-fix row's columns or ciphertext.
    func testAmnestyLeavesV1SeedRowByteIdenticalAfterV2Insert() async throws {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let bytes = Data("pre-fix clip".utf8)
        let v1Hash = crypto.mac(bytes)                        // old scheme: raw concatenation, no framing
        let seed = makeItem("pre-fix clip", hash: v1Hash, pinned: true,
                            capturedAt: now.addingTimeInterval(-1000), expiresAt: now.addingTimeInterval(500))
        try await store.insert(seed)
        let before = try await immutableColumns(seed.id)
        let sealedBefore = try await ciphertext(seed.id, uti: PasteboardUTI.utf8PlainText)

        let v2Hash = crypto.mac(CaptureCoordinator.fingerprintInput([(uti: PasteboardUTI.utf8PlainText, payload: bytes)]))
        XCTAssertNotEqual(v1Hash, v2Hash, "the v1 and v2 digests of identical content differ (the amnesty)")
        let recopy = makeItem("pre-fix clip", hash: v2Hash, capturedAt: now, expiresAt: now.addingTimeInterval(60))
        let outcome = try await store.insertOrBump(recopy, now: now)

        XCTAssertEqual(outcome, .inserted(purgedExpiredTwin: nil), "no twin matched the v2 digest; a fresh row is inserted")
        let v1IDs = try await idsWithHash(v1Hash)
        XCTAssertEqual(v1IDs, [seed.id.uuidString])
        let v2IDs = try await idsWithHash(v2Hash)
        XCTAssertEqual(v2IDs, [recopy.id.uuidString])
        let after = try await immutableColumns(seed.id)
        XCTAssertEqual(after, before, "the pre-fix row is byte-identical: not bumped, not re-TTL'd, not touched")
        let sealedAfter = try await ciphertext(seed.id, uti: PasteboardUTI.utf8PlainText)
        XCTAssertEqual(sealedAfter, sealedBefore,
                       "the seed's ciphertext is untouched by the neighbouring fresh insert")
    }

    // MARK: - recent() ordering with last_seen_at

    // COVERAGE (C ordering: pinned DESC outranks last_seen_at DESC). A bumped unpinned row that was
    // seen more recently than a pinned row must still sort BELOW the pinned one.
    func testPinnedRowOutranksBumpedUnpinnedInRecent() async throws {
        let base = Date(timeIntervalSince1970: 1_750_000_000)
        let pinnedHash = Data(repeating: 0xA1, count: 32)
        let unpinnedHash = Data(repeating: 0xA2, count: 32)
        let pinned = makeItem("pinned older", hash: pinnedHash, pinned: true, capturedAt: base)
        let unpinned = makeItem("unpinned newer", hash: unpinnedHash, pinned: false, capturedAt: base.addingTimeInterval(1))
        try await store.insert(pinned)
        try await store.insert(unpinned)

        // Bump the unpinned row far past the pinned row's last_seen. Ordering is pinned DESC first.
        _ = try await store.insertOrBump(
            makeItem("unpinned newer", hash: unpinnedHash, capturedAt: base.addingTimeInterval(1)),
            now: base.addingTimeInterval(10_000))

        let rows = try await query.recent(now: base.addingTimeInterval(20_000))
        XCTAssertEqual(rows.map(\.id), [pinned.id, unpinned.id],
                       "pinned DESC beats last_seen_at DESC: a bumped unpinned row never jumps above a pinned one")
    }

    // COVERAGE (C wiring: last_seen_at reaches HistoryRow.lastSeenAt). recent() populates the field
    // from the NOT NULL column, reflecting the bump's injected now, while capturedAt stays the
    // first-copy fact.
    func testRecentPopulatesLastSeenAtFromBumpedColumn() async throws {
        let base = Date(timeIntervalSince1970: 1_750_000_000)
        let hash = Data(repeating: 0xB3, count: 32)
        let seed = makeItem("seen tracking", hash: hash, capturedAt: base)
        try await store.insert(seed)

        let bumpNow = base.addingTimeInterval(777)
        _ = try await store.insertOrBump(makeItem("seen tracking", hash: hash, capturedAt: base), now: bumpNow)

        let row = try await query.recent(now: base.addingTimeInterval(1000)).first(where: { $0.id == seed.id })
        let lastSeen = try XCTUnwrap(row?.lastSeenAt, "recent() populates lastSeenAt from the NOT NULL column")
        XCTAssertEqual(lastSeen.timeIntervalSince1970, bumpNow.timeIntervalSince1970, accuracy: 0.001,
                       "the HistoryRow's lastSeenAt reflects the bump's injected now")
        let capturedAt = try XCTUnwrap(row?.capturedAt)
        XCTAssertEqual(capturedAt.timeIntervalSince1970, base.timeIntervalSince1970, accuracy: 0.001,
                       "captured_at stays the first-copy fact")
    }

    // MARK: - v6 migration effect (index existence, not just the identifier)

    // COVERAGE (the chain tests pin that "v6" RAN; this pins it actually created the index both hot
    // recency queries now order by). A dropped CREATE INDEX body would still register "v6".
    func testV6MigrationCreatesLastSeenAtIndex() async throws {
        let exists = try await indexExists("items_last_seen_at_idx", in: store)
        XCTAssertTrue(exists, "the v6 migration creates items_last_seen_at_idx on a fresh database")
    }

    // COVERAGE (existing-user upgrade, exact v5 -> v6): a database already at v5 (every column
    // present, only the fix-16 index missing) applies ONLY v6, gains the index, and recent() (which
    // now SELECTs and orders by last_seen_at) reads back a round-tripped row.
    func testUpgradeFromV5DatabaseAppliesThroughV8AndCreatesIndex() async throws {
        let path = NSTemporaryDirectory() + "copyfrost-fix16-v5-\(UUID().uuidString).sqlite"
        defer { try? FileManager.default.removeItem(atPath: path) }
        try Self.seedV5Database(at: path)

        let upgraded = try ClipStore(databasePath: path, crypto: crypto)
        XCTAssertEqual(upgraded.appliedMigrationsThisLaunch, ["v6", "v7", "v8", "v9"],
                       "a v5 DB gains the recency index and protected metadata")
        let indexPresent = try await indexExists("items_last_seen_at_idx", in: upgraded)
        XCTAssertTrue(indexPresent, "the upgrade creates the last_seen_at index in place")

        let bytes = Data("survives upgrade".utf8)
        let item = ClipItem(
            contentRefs: [ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
            primaryType: .text, byteSize: bytes.count, contentHash: Self.randomHash(),
            encryption: EncryptionMetadata(keyID: crypto.keyID)
        )
        try await upgraded.insert(item)
        let upgradedQuery = HistoryQuery(dbQueue: upgraded.dbQueue, crypto: crypto)
        let row = try await upgradedQuery.recent().first(where: { $0.id == item.id })
        XCTAssertNotNil(row?.lastSeenAt, "recent() reads last_seen_at on the upgraded DB (schema intact, index present)")
    }

    func testRevocationCancelsNewInsertAndRollsBackBumpOrReplacement() async throws {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        for allowed in 0...2 {
            let item = makeItem("fresh", hash: Self.randomHash(), capturedAt: now)
            do {
                _ = try await store.insertOrBump(item, now: now, ifCurrent: Self.validForChecks(allowed))
                XCTFail("Revoked insert must throw")
            } catch is CancellationError {}
            let ids = try await idsWithHash(item.contentHash)
            XCTAssertTrue(ids.isEmpty)
        }
        for offset in [-1.0, 60.0] {
            let hash = Self.randomHash()
            let original = makeItem("old", hash: hash, capturedAt: now, expiresAt: now.addingTimeInterval(offset))
            try await store.insert(original)
            let before = try await ciphertext(original.id, uti: PasteboardUTI.utf8PlainText)
            let recopy = makeItem("old", hash: hash, primaryType: .credential)
            do {
                _ = try await store.insertOrBump(recopy, now: now, ifCurrent: Self.validForChecks(2))
                XCTFail("Revoked recopy must roll back")
            } catch is CancellationError {}
            let ids = try await idsWithHash(hash)
            let row = try await immutableColumns(original.id)
            let after = try await ciphertext(original.id, uti: PasteboardUTI.utf8PlainText)
            XCTAssertEqual(ids, [original.id.uuidString])
            XCTAssertEqual(row.primaryType, PrimaryType.text.rawValue)
            XCTAssertEqual(after, before)
        }
    }

    func testProtectedRecopyEscalatesInPlaceAndNeverExtendsDeadline() async throws {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let text = "sample notebook"
        let hash = crypto.mac(Data(text.utf8))
        var original = makeItem(text, hash: hash, capturedAt: now)
        original.sourceBundleID = "org.example.first"
        try await store.insert(original)
        let deadline = now.addingTimeInterval(60)
        var incoming = makeItem(text, hash: hash, capturedAt: now, expiresAt: deadline)
        incoming.classifierLabels = [.apiKey]
        incoming.sourceBundleID = "org.example.second"
        let outcome = try await store.insertOrBump(incoming, now: now)
        XCTAssertEqual(outcome, .protectionChanged(original.id))
        for expiry in [nil, now.addingTimeInterval(300)] {
            let ordinary = makeItem(text, hash: hash, capturedAt: now, expiresAt: expiry)
            _ = try await store.insertOrBump(ordinary, now: now.addingTimeInterval(1))
            let rows = try await query.recent(now: now)
            let row = try XCTUnwrap(rows.first)
            XCTAssertEqual(row.id, original.id)
            XCTAssertTrue(row.isProtected)
            XCTAssertTrue(row.preview.isEmpty)
            XCTAssertNil(row.sourceBundleID)
            XCTAssertEqual(row.expiresAt, deadline)
            let request = try await query.pasteRequest(for: row.id, now: now)
            XCTAssertEqual(request?.sourceBundleID, original.sourceBundleID)
            XCTAssertEqual(request?.concealed, true)
            let index = try await query.indexableEntries(now: now)
            XCTAssertTrue(index.isEmpty)
            let revealed = try await query.revealContentBypassingMask(for: row.id, now: now)
            XCTAssertEqual(revealed, text)
        }
        let count = try await query.count(now: deadline.addingTimeInterval(1))
        XCTAssertEqual(count, 0)
    }

    func testProtectedCaptureAndRecopyHonorSelectedRuleWithoutExtendingEarlierDeadline() async throws {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let hash = Self.randomHash()
        var item = makeItem("fixture", hash: hash, primaryType: .credential, capturedAt: now)
        item.retention = .minutes(3)
        _ = try await store.insertOrBump(item, now: now)
        let first = try await query.deliveryRow(for: item.id, now: now)
        XCTAssertEqual(first?.expiresAt, now.addingTimeInterval(180))

        let later = now.addingTimeInterval(30)
        var again = makeItem("fixture", hash: hash, primaryType: .credential, capturedAt: later)
        again.retention = .minutes(1)
        _ = try await store.insertOrBump(again, now: later)
        let shorter = try await query.deliveryRow(for: item.id, now: later)
        XCTAssertEqual(shorter?.expiresAt, later.addingTimeInterval(60))
        again.retention = .forever
        _ = try await store.insertOrBump(again, now: later)
        let kept = try await query.deliveryRow(for: item.id, now: later)
        XCTAssertEqual(kept?.expiresAt, shorter?.expiresAt)
        let use = later.addingTimeInterval(10)
        _ = try await store.recordSuccessfulPaste(id: item.id, revision: XCTUnwrap(kept?.revision), now: use)
        let renewed = try await query.deliveryRow(for: item.id, now: use)
        XCTAssertEqual(renewed?.expiresAt, use.addingTimeInterval(60))
    }

    func testManualProtectionKeepsShortCustomTTLWhenRecopied() async throws {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let hash = Self.randomHash()
        let original = makeItem("custom", hash: hash, capturedAt: now)
        try await store.insert(original)
        let deadline = now.addingTimeInterval(30)
        try await store.setExpiry(deadline, id: original.id, now: now)
        _ = try await store.reclassifyAsCredential(id: original.id, now: now)
        _ = try await store.insertOrBump(makeItem("custom", hash: hash), now: now)
        let rows = try await query.recent(now: now)
        XCTAssertEqual(rows.first?.isProtected, true)
        XCTAssertEqual(rows.first?.expiresAt, deadline)
    }

    private func addLegacyRow(
        to path: String, keyID: UUID, sealedBy box: CryptoBox, label: String
    ) async throws -> (id: UUID, ciphertext: Data) {
        let id = UUID()
        let bytes = Data(label.utf8)
        let uti = PasteboardUTI.utf8PlainText
        let sealed = try box.seal(bytes, aad: Data((id.uuidString + uti).utf8))
        let old = try DatabaseQueue(path: path)
        try await old.write { db in
            try db.execute(sql: """
                INSERT INTO items (id, captured_at, last_seen_at, expires_at, primary_type, source_device,
                    pinned, byte_size, content_hash, labels_json, key_id, cloud_state, char_count, mask_head, mask_tail)
                VALUES (?, 1, 1, 2, 'credential', 'thisMac', 1, 16, ?, '[]', ?, 'local', 16, 'abcd', 'wxyz')
                """, arguments: [id.uuidString, box.mac(bytes), keyID.uuidString])
            try db.execute(sql: """
                INSERT INTO payloads (item_id, uti, byte_size, ciphertext, nonce, tag) VALUES (?, ?, 16, ?, ?, ?)
                """, arguments: [id.uuidString, uti, sealed.ciphertext, sealed.nonce, sealed.tag])
        }
        return (id, sealed.ciphertext)
    }

    private func seedRepresentations(
        in path: String, pairs: [(uti: String, payload: Data)], protected: Bool = false
    ) async throws -> UUID {
        let id = UUID()
        let box = try XCTUnwrap(crypto)
        let hash = box.mac(CaptureCoordinator.fingerprintInput(pairs.filter { $0.uti != PasteboardUTI.ocrText }))
        let old = try DatabaseQueue(path: path)
        try await old.write { db in
            try db.execute(sql: """
                INSERT INTO items (id, captured_at, last_seen_at, expires_at, primary_type, source_device,
                                   pinned, byte_size, content_hash, labels_json, key_id, cloud_state)
                VALUES (?, 1, 1, 100, ?, 'thisMac', 1, 32, ?, '[]', ?, 'local')
                """, arguments: [id.uuidString, protected ? "credential" : "text", hash, box.keyID.uuidString])
            for (type, data) in pairs {
                let payload = try box.seal(data, aad: Data((id.uuidString + type).utf8))
                try db.execute(sql: """
                    INSERT INTO payloads (item_id, uti, byte_size, ciphertext, nonce, tag) VALUES (?, ?, ?, ?, ?, ?)
                    """, arguments: [id.uuidString, type, data.count, payload.ciphertext, payload.nonce, payload.tag])
            }
        }
        return id
    }

    func testUpgradeProtectsPreviouslyUninspectedHTMLAndOCRBeforeAnyRead() async throws {
        let path = NSTemporaryDirectory() + "copyfrost-siblings-\(UUID().uuidString).sqlite"
        defer { try? FileManager.default.removeItem(atPath: path) }
        try Self.seedV5Database(at: path)
        let embedded = Data("Visit https://demo:a'b@example.org/path now".utf8)
        let htmlID = try await seedRepresentations(in: path, pairs: [
            (PasteboardUTI.utf8PlainText, Data("ordinary title".utf8)), (PasteboardUTI.html, embedded)
        ])
        let ocrID = try await seedRepresentations(in: path, pairs: [
            (PasteboardUTI.png, Data([1, 2, 3])), (PasteboardUTI.ocrText, embedded)
        ])
        let safeID = try await seedRepresentations(in: path, pairs: [
            (PasteboardUTI.utf8PlainText, Data("unchanged text".utf8))
        ])
        let upgraded = try ClipStore(databasePath: path, crypto: crypto)
        let read = HistoryQuery(dbQueue: upgraded.dbQueue, crypto: crypto)
        for id in [htmlID, ocrID] {
            let item = try await read.deliveryRow(for: id)
            let request = try await read.pasteRequest(for: id)
            XCTAssertTrue(try XCTUnwrap(item).isProtected)
            XCTAssertEqual(request?.concealed, true)
            XCTAssertEqual(request?.formats.contains { $0.uti == PasteboardUTI.ocrText }, false)
        }
        let entries = try await read.indexableEntries()
        XCTAssertEqual(entries.map(\.id), [safeID])
        let rows = try await read.recent()
        XCTAssertEqual(rows.count, 3)
        XCTAssertTrue(rows.allSatisfy(\.pinned))
    }

    func testLegacyReorderedLinkStillBumpsTheManuallyProtectedRow() async throws {
        let path = NSTemporaryDirectory() + "copyfrost-legacy-link-\(UUID().uuidString).sqlite"
        defer { try? FileManager.default.removeItem(atPath: path) }
        try Self.seedV5Database(at: path)
        let data = Data("https://x.co/a".utf8)
        let pairs = [(uti: PasteboardUTI.utf8PlainText, payload: data), (uti: PasteboardUTI.url, payload: data)]
        let original = try await seedRepresentations(in: path, pairs: Array(pairs.reversed()), protected: true)
        let upgraded = try ClipStore(databasePath: path, crypto: crypto)
        let incoming = ClipItem(
            contentRefs: pairs.map { ContentRef(uti: $0.uti, storage: .inline($0.payload), byteSize: $0.payload.count) },
            primaryType: .link, byteSize: 2 * data.count,
            contentHash: crypto.mac(CaptureCoordinator.fingerprintInput(pairs)),
            encryption: EncryptionMetadata(keyID: crypto.keyID)
        )
        let result = try await upgraded.insertOrBump(incoming, now: Date(timeIntervalSince1970: 20))
        XCTAssertEqual(result, .bumped)
        let read = HistoryQuery(dbQueue: upgraded.dbQueue, crypto: crypto)
        let rows = try await read.recent()
        XCTAssertEqual(rows.map(\.id), [original])
        XCTAssertEqual(rows.first?.isProtected, true)
        XCTAssertEqual(rows.first?.expiresAt, Date(timeIntervalSince1970: 100))
        let indexed = try await read.indexableEntries()
        XCTAssertTrue(indexed.isEmpty)
    }

    func testUpgradeKeepsBothPinsAndSharesProtectionAcrossOldFormatOrders() async throws {
        let path = NSTemporaryDirectory() + "copyfrost-legacy-pair-\(UUID().uuidString).sqlite"
        defer { try? FileManager.default.removeItem(atPath: path) }
        try Self.seedV5Database(at: path)
        let data = Data("https://x.co/a".utf8)
        let pairs = [(uti: PasteboardUTI.utf8PlainText, payload: data), (uti: PasteboardUTI.url, payload: data)]
        let protected = try await seedRepresentations(in: path, pairs: Array(pairs.reversed()), protected: true)
        let ordinary = try await seedRepresentations(in: path, pairs: pairs)
        let upgraded = try ClipStore(databasePath: path, crypto: crypto)
        let read = HistoryQuery(dbQueue: upgraded.dbQueue, crypto: crypto)
        let rows = try await read.recent()
        XCTAssertEqual(Set(rows.map(\.id)), [protected, ordinary])
        XCTAssertTrue(rows.allSatisfy { $0.pinned && $0.isProtected })
        let entries = try await read.indexableEntries()
        XCTAssertTrue(entries.isEmpty)

        try await upgraded.dbQueue.write { db in
            try db.execute(sql: "UPDATE items SET canonical_hash = NULL WHERE id = ?", arguments: [protected.uuidString])
        }
        do {
            _ = try await read.pasteRequest(for: protected)
            XCTFail("A changed alias must invalidate its signed policy")
        } catch StoredPolicy.Failure.invalidMetadata {}
    }

    func testUnreadableLegacyTextStaysUnreadableAndPreservesOriginalBytes() async throws {
        try await checkUnreadableLegacyText(truncated: false)
    }

    func testTruncatedLegacyCiphertextIsReportedAsUnreadable() async throws {
        try await checkUnreadableLegacyText(truncated: true)
    }

    private func checkUnreadableLegacyText(truncated: Bool) async throws {
        let path = NSTemporaryDirectory() + "copyfrost-unreadable-\(UUID().uuidString).sqlite"
        defer { try? FileManager.default.removeItem(atPath: path) }
        try Self.seedV5Database(at: path)
        let damaged = try await seedRepresentations(in: path, pairs: [
            (PasteboardUTI.utf8PlainText, Data("ordinary damaged fixture".utf8))
        ])
        let control = try await seedRepresentations(in: path, pairs: [
            (PasteboardUTI.utf8PlainText, Data("ordinary intact fixture".utf8))
        ])
        let legacy = try DatabaseQueue(path: path)
        let ciphertext = try await legacy.write { db in
            let damage = truncated
                ? "UPDATE payloads SET ciphertext = zeroblob(0) WHERE item_id = ?"
                : "UPDATE payloads SET tag = zeroblob(16) WHERE item_id = ?"
            try db.execute(sql: damage, arguments: [damaged.uuidString])
            return try Data.fetchOne(db, sql: "SELECT ciphertext FROM payloads WHERE item_id = ?", arguments: [damaged.uuidString])
        }
        let upgraded = try ClipStore(databasePath: path, crypto: crypto)
        let query = HistoryQuery(dbQueue: upgraded.dbQueue, crypto: crypto)
        let recorder = DecryptFailureSummaryRecorder()
        await query.setFailureSink { recorder.record($0) }
        let rows = try await query.recent()
        let broken = try XCTUnwrap(rows.first { $0.id == damaged })
        XCTAssertTrue(broken.unreadable)
        XCTAssertFalse(broken.isProtected)
        XCTAssertEqual(recorder.summaries.count, 1)
        let request = try await query.pasteRequest(for: damaged)
        XCTAssertNil(request)
        let entries = try await query.indexableEntries()
        XCTAssertEqual(entries.map(\.id), [control])
        let retained = try await upgraded.dbQueue.read { db in
            try Data.fetchOne(db, sql: "SELECT ciphertext FROM payloads WHERE item_id = ?", arguments: [damaged.uuidString])
        }
        XCTAssertEqual(try XCTUnwrap(retained), try XCTUnwrap(ciphertext))
    }

    func testUnreadableOCRDoesNotBreakProtectedLegacyImageMatching() async throws {
        let path = NSTemporaryDirectory() + "copyfrost-ocr-order-\(UUID().uuidString).sqlite"
        defer { try? FileManager.default.removeItem(atPath: path) }
        try Self.seedV5Database(at: path)
        let png = (uti: PasteboardUTI.png, payload: Data([1, 2, 3]))
        let tiff = (uti: PasteboardUTI.tiff, payload: Data([4, 5, 6]))
        let id = try await seedRepresentations(in: path, pairs: [
            tiff, png, (PasteboardUTI.ocrText, Data("text sidecar".utf8))
        ], protected: true)
        let legacy = try DatabaseQueue(path: path)
        try await legacy.write { db in
            try db.execute(sql: "UPDATE payloads SET tag = zeroblob(16) WHERE uti = ?", arguments: [PasteboardUTI.ocrText])
        }
        let upgraded = try ClipStore(databasePath: path, crypto: crypto)
        let pairs = [png, tiff]
        let recopy = ClipItem(
            contentRefs: pairs.map { ContentRef(uti: $0.uti, storage: .inline($0.payload), byteSize: $0.payload.count) },
            primaryType: .image, byteSize: 6, contentHash: crypto.mac(CaptureCoordinator.fingerprintInput(pairs)),
            encryption: EncryptionMetadata(keyID: crypto.keyID)
        )
        let result = try await upgraded.insertOrBump(recopy, now: Date(timeIntervalSince1970: 20))
        XCTAssertEqual(result, .bumped)
        let query = HistoryQuery(dbQueue: upgraded.dbQueue, crypto: crypto)
        let rows = try await query.recent()
        XCTAssertEqual(rows.map(\.id), [id])
        let original = try XCTUnwrap(rows.first)
        XCTAssertTrue(original.pinned)
        XCTAssertTrue(original.isProtected)
        XCTAssertEqual(original.expiresAt, Date(timeIntervalSince1970: 100))
    }

    func testLegacyMatchingIDWithWrongKeyRefusesBeforeAnyMigration() async throws {
        let path = NSTemporaryDirectory() + "copyfrost-wrong-key-\(UUID().uuidString).sqlite"
        defer { try? FileManager.default.removeItem(atPath: path) }
        try Self.seedV5Database(at: path)
        let original = try await addLegacyRow(to: path, keyID: crypto.keyID, sealedBy: crypto, label: "abcd12345678wxyz")
        let wrong = CryptoBox(key: SymmetricKey(size: .bits256), keyID: crypto.keyID)
        XCTAssertThrowsError(try ClipStore(databasePath: path, crypto: wrong))
        let dbQueue = try DatabaseQueue(path: path)
        try await dbQueue.read { db in
            let applied = try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations ORDER BY identifier")
            XCTAssertEqual(applied, ["v1", "v2", "v3", "v4", "v5"])
            let row = try XCTUnwrap(Row.fetchOne(db, sql: "SELECT mask_head, mask_tail, ciphertext FROM items JOIN payloads ON id = item_id"))
            XCTAssertEqual(row["mask_head"] as String, "abcd")
            XCTAssertEqual(row["mask_tail"] as String, "wxyz")
            XCTAssertEqual(row["ciphertext"] as Data, original.ciphertext)
        }
    }

    func testRecoverySkipsOlderUnreadablePayloadWhenAnotherRowAuthenticates() async throws {
        let path = NSTemporaryDirectory() + "copyfrost-recovery-\(UUID().uuidString).sqlite"
        defer { try? FileManager.default.removeItem(atPath: path) }
        try Self.seedV5Database(at: path)
        let foreign = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let old = try await addLegacyRow(to: path, keyID: foreign.keyID, sealedBy: foreign, label: "abcd00000000wxyz")
        let valid = try await addLegacyRow(to: path, keyID: crypto.keyID, sealedBy: crypto, label: "abcd12345678wxyz")
        let upgraded = try ClipStore(databasePath: path, crypto: crypto)
        XCTAssertEqual(upgraded.appliedMigrationsThisLaunch, ["v6", "v7", "v8", "v9"])
        let reopened = try ClipStore(databasePath: path, crypto: crypto)
        XCTAssertTrue(reopened.appliedMigrationsThisLaunch.isEmpty)
        let read = HistoryQuery(dbQueue: reopened.dbQueue, crypto: crypto)
        let validRequest = try await read.pasteRequest(for: valid.id)
        XCTAssertEqual(validRequest?.plainText, "abcd12345678wxyz")
        let broken = try await read.pasteRequest(for: old.id)
        XCTAssertNil(broken)
        let originalCipher = try await reopened.dbQueue.read { db in
            try Data.fetchOne(db, sql: "SELECT ciphertext FROM payloads WHERE item_id = ?", arguments: [old.id.uuidString])
        }
        XCTAssertEqual(originalCipher, old.ciphertext)
    }

    func testLegacyUnknownLifetimeIsNotSynthesizedFromLastSeenOnPromotion() async throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: path) }
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let deadline = now.addingTimeInterval(600)
        let box = try XCTUnwrap(crypto)
        try Self.seedV5Database(at: path.path)
        let id = try await seedRepresentations(in: path.path, pairs: [
            (PasteboardUTI.utf8PlainText, Data("alpha".utf8))
        ], protected: true)
        let queue = try DatabaseQueue(path: path.path)
        try await queue.write { db in
            try db.alter(table: "items") { t in
                t.add(column: "policy_mac", .blob)
                t.add(column: "canonical_hash", .blob)
            }
            try db.execute(sql: "INSERT INTO grdb_migrations(identifier) VALUES ('v6'), ('v7'), ('v8')")
            try db.execute(sql: "UPDATE items SET pinned = 0, last_seen_at = ?, expires_at = ? WHERE id = ?",
                           arguments: [now.addingTimeInterval(-604800).timeIntervalSince1970,
                                       deadline.timeIntervalSince1970, id.uuidString])
            try StoredPolicy.sign(db, id: id.uuidString, crypto: box)
        }
        let upgraded = try ClipStore(databasePath: path.path, crypto: box)
        let reader = HistoryQuery(dbQueue: upgraded.dbQueue, crypto: box)
        let row = try await reader.deliveryRow(for: id, now: now)
        let used = now.addingTimeInterval(300)
        let promoted = try await upgraded.recordSuccessfulPaste(id: id, revision: XCTUnwrap(row?.revision), now: used)
        XCTAssertTrue(promoted)
        let reopened = try ClipStore(databasePath: path.path, crypto: box)
        let check = HistoryQuery(dbQueue: reopened.dbQueue, crypto: box)
        let saved = try await check.deliveryRow(for: id, now: used)
        XCTAssertEqual(saved?.lastSeenAt, used)
        XCTAssertEqual(saved?.expiresAt, deadline)
        let gone = try await check.deliveryRow(for: id, now: deadline.addingTimeInterval(1))
        XCTAssertTrue(gone == nil)
    }

    func testLegacyJSONRecopyUpdatesCategoryAndLifetimeUnlessProtected() async throws {
        let text = #"{"a":1}"#
        let pairs = [(uti: PasteboardUTI.utf8PlainText, payload: Data(text.utf8))]
        let box = try XCTUnwrap(crypto)
        let hash = box.mac(CaptureCoordinator.fingerprintInput(pairs))
        let now = Date(timeIntervalSince1970: 20)
        for protected in [false, true] {
            let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: path) }
            try Self.seedV5Database(at: path.path)
            let id = try await seedRepresentations(in: path.path, pairs: pairs, protected: protected)
            let upgraded = try ClipStore(databasePath: path.path, crypto: box)
            let reader = HistoryQuery(dbQueue: upgraded.dbQueue, crypto: box)
            let item = makeItem(text, hash: hash, primaryType: .data, capturedAt: now, expiresAt: now.addingTimeInterval(500))
            let outcome = try await upgraded.insertOrBump(item, now: now)
            XCTAssertEqual(outcome, .bumped)
            let rows = try await reader.recent(now: now)
            let saved = try XCTUnwrap(rows.first)
            XCTAssertEqual(saved.id, id)
            XCTAssertTrue(saved.pinned)
            XCTAssertEqual(saved.primaryType, protected ? .credential : .data)
            XCTAssertEqual(saved.expiresAt, protected ? Date(timeIntervalSince1970: 100) : item.expiresAt)
            XCTAssertEqual(saved.isProtected, protected)
        }
    }

    func testLegacyMixedExternalAndUnverifiedURLCannotPartiallyPaste() async throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: path) }
        try Self.seedV5Database(at: path.path)
        let plain = (PasteboardUTI.utf8PlainText, Data("alpha".utf8))
        let mixed = try await seedRepresentations(in: path.path, pairs: [plain])
        let oldFile = try await seedRepresentations(in: path.path, pairs: [
            (PasteboardUTI.fileURL, Data(path.absoluteString.utf8))
        ])
        let queue = try DatabaseQueue(path: path.path)
        try await queue.write { db in
            try db.execute(sql: "INSERT INTO payloads (item_id, uti, byte_size, blob_path) VALUES (?, ?, 5, ?)",
                           arguments: [mixed.uuidString, PasteboardUTI.png, "synthetic-legacy-blob"])
        }
        let upgraded = try ClipStore(databasePath: path.path, crypto: crypto)
        let reader = HistoryQuery(dbQueue: upgraded.dbQueue, crypto: crypto)
        let rows = try await reader.recent()
        XCTAssertEqual(rows.count, 2)
        let legacy = try XCTUnwrap(rows.first { $0.id == oldFile })
        XCTAssertTrue(legacy.requiresRecopy && !legacy.isAvailable && legacy.quickNumber == nil)
        let media = try await reader.mediaPreview(for: oldFile, revision: XCTUnwrap(legacy.revision))
        XCTAssertTrue(media == nil)
        for id in [mixed, oldFile] {
            let request = try await reader.pasteRequest(for: id)
            XCTAssertTrue(request == nil)
        }
    }

    #if DEBUG && COPYFROST_TELEMETRY
    func testReportingExcludesRedactedPersonalAndPreviouslyProtectedTwins() async throws {
        let now = Date()
        for kind in [PrimaryType.credential, .personalInfo, .text, .code] {
            let hash = Self.randomHash()
            var item = makeItem("alpha", hash: hash, primaryType: kind, capturedAt: now)
            item.redacted = kind == .text
            let first = try await store.insertOrBumpReporting(item, now: now, ifCurrent: { true })
            XCTAssertEqual(first.eligibleType, kind == .code ? .code : nil)
            let duplicate = makeItem("alpha", hash: hash, primaryType: .text, capturedAt: now)
            let again = try await store.insertOrBumpReporting(duplicate, now: now, ifCurrent: { true })
            XCTAssertEqual(again.outcome, .bumped)
            XCTAssertEqual(again.eligibleType, kind == .code ? .text : nil)
        }
    }
    #endif

    func testV9MigrationRejectsForgedPolicyEvenWithAnotherValidRow() async throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: path) }
        let box = try XCTUnwrap(crypto)
        try Self.seedV5Database(at: path.path)
        let first = try await addLegacyRow(to: path.path, keyID: box.keyID, sealedBy: box, label: "first fixture")
        let second = try await addLegacyRow(to: path.path, keyID: box.keyID, sealedBy: box, label: "second fixture")
        let queue = try DatabaseQueue(path: path.path)
        try await queue.write { db in
            try db.alter(table: "items") { t in
                t.add(column: "policy_mac", .blob)
                t.add(column: "canonical_hash", .blob)
            }
            try db.execute(sql: "INSERT INTO grdb_migrations(identifier) VALUES ('v6'), ('v7'), ('v8')")
            for id in [first.id, second.id] {
                try StoredPolicy.sign(db, id: id.uuidString, crypto: box)
            }
            try db.execute(sql: "UPDATE items SET primary_type = 'text' WHERE id = ?", arguments: [second.id.uuidString])
        }
        do {
            _ = try ClipStore(databasePath: path.path, crypto: box)
            XCTFail("Migration must verify every existing row before adding signed fields")
        } catch StoredPolicy.Failure.invalidMetadata {}
        let rolledBack = try await queue.read { db in
            let versions = try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations")
            let raw = try Data.fetchOne(db, sql: "SELECT ciphertext FROM payloads WHERE item_id = ?",
                                        arguments: [second.id.uuidString])
            let orderExists = try db.tableExists("history_order")
            return !versions.contains("v9") && !orderExists && raw == second.ciphertext
        }
        XCTAssertTrue(rolledBack)
    }

    func testLegacyCorrectionNeedsExplicitChoiceAndSurvivesReopeningWithoutChangingCiphertext() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try Self.seedV5Database(at: url.path)
        let box = try XCTUnwrap(crypto)
        let legacy = try await addLegacyRow(to: url.path, keyID: box.keyID, sealedBy: box, label: "abcd12345678wxyz")
        let upgraded = try ClipStore(databasePath: url.path, crypto: box)
        let read = HistoryQuery(dbQueue: upgraded.dbQueue, crypto: box)
        let original = try await read.deliveryRow(for: legacy.id)
        let version = try XCTUnwrap(original?.revision)
        let candidate = try await upgraded.planSecretCorrection(id: legacy.id, revision: version)
        let plan = try XCTUnwrap(candidate)
        XCTAssertEqual(plan.origin, .legacy)
        XCTAssertNil(plan.original)
        XCTAssertTrue(plan.destinations.contains(.text))
        let denied = try await upgraded.correctSecret(confirming: plan, destination: .text,
                                                       authenticate: { false }, ifCurrent: { true })
        XCTAssertFalse(denied)
        let protected = try await read.pasteRequest(for: legacy.id)
        XCTAssertEqual(protected?.concealed, true)
        let corrected = try await upgraded.correctSecret(confirming: plan, destination: .text,
                                                         authenticate: { true }, ifCurrent: { true })
        XCTAssertTrue(corrected)
        let reopened = try ClipStore(databasePath: url.path, crypto: box)
        let reader = HistoryQuery(dbQueue: reopened.dbQueue, crypto: box)
        let rows = try await reader.recent()
        let row = try XCTUnwrap(rows.first)
        XCTAssertEqual(row.id, legacy.id)
        XCTAssertFalse(row.isProtected)
        XCTAssertTrue(row.pinned)
        XCTAssertEqual(row.expiresAt, original?.expiresAt)
        XCTAssertEqual(row.quickNumber, 1)
        XCTAssertTrue(row.maskHead == nil && row.maskTail == nil)
        let cipher = try await reopened.dbQueue.read { db in
            try Data.fetchOne(db, sql: "SELECT ciphertext FROM payloads WHERE item_id = ?", arguments: [legacy.id.uuidString])
        }
        XCTAssertTrue(cipher == legacy.ciphertext)
    }

    func testV7MigratesLegacyFragmentsWithoutChangingPinnedPayload() async throws {
        let path = NSTemporaryDirectory() + "copyfrost-policy-\(UUID().uuidString).sqlite"
        defer { try? FileManager.default.removeItem(atPath: path) }
        try Self.seedV5Database(at: path)
        let box = try XCTUnwrap(crypto)
        let bytes = Data("abcd12345678wxyz".utf8)
        let original = try await addLegacyRow(to: path, keyID: UUID(), sealedBy: box, label: "abcd12345678wxyz")
        let id = original.id
        let upgraded = try ClipStore(databasePath: path, crypto: box)
        let read = HistoryQuery(dbQueue: upgraded.dbQueue, crypto: box)
        let rows = try await read.recent()
        let row = try XCTUnwrap(rows.first)
        XCTAssertTrue(row.pinned)
        XCTAssertEqual(row.quickNumber, 1)
        XCTAssertEqual(row.secretOrigin, .legacy)
        let changed = try await upgraded.moveOutOfSecrets(id: id, revision: XCTUnwrap(row.revision))
        XCTAssertFalse(changed)
        XCTAssertEqual(row.maskHead, "abcd")
        XCTAssertEqual(row.maskTail, "wxyz")
        let raw = try await upgraded.dbQueue.read { db -> (String, String, Data) in
            let record = try XCTUnwrap(Row.fetchOne(db, sql: "SELECT mask_head, mask_tail, ciphertext FROM items JOIN payloads ON id = item_id"))
            return (record["mask_head"], record["mask_tail"], record["ciphertext"])
        }
        XCTAssertNotEqual(raw.0, "abcd")
        XCTAssertNotEqual(raw.1, "wxyz")
        XCTAssertEqual(raw.2, original.ciphertext)
        let restored = try await read.pasteRequest(for: id)
        XCTAssertEqual(restored?.formats.first?.data, bytes)
        XCTAssertEqual(restored?.concealed, true)
    }
}
