// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import CryptoKit
import GRDB
@testable import CopyFrostCore

/// GRDB's subscript traps on a NULL or a value of another type. In a stored record that is damage like any
/// other: the app starts, lists the record as unreadable and can delete it.
final class DamagedRecordTypeTests: ClipStoreTestCase {
    private let now = Date(timeIntervalSince1970: 1_750_000_000)
    private var folder: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() {
        super.tearDown()
        try? FileManager.default.removeItem(at: folder)
    }

    private static let text = ["x'FF'", "CAST(%@ AS BLOB)"]
    private static let columns: [(name: String, values: [String])] = [
        ("primary_type", ["NULL"] + text), ("labels_json", ["NULL"] + text), ("revision", ["NULL"] + text),
        ("key_id", ["NULL"] + text), ("source_bundle_id", text), ("source_app_name", text),
        ("secret_origin", ["x'FF'"]), ("prior_type", ["x'FF'"]), ("file_availability", ["x'FF'"]),
        ("file_name", ["x'FF'"]), ("mask_head", ["x'FF'"]), ("mask_tail", ["x'FF'"]),
        ("last_seen_at", ["NULL", "'text'", "x'FF'"]), ("captured_at", ["NULL", "'text'", "x'FF'"]),
        ("byte_size", ["NULL", "'text'", "1.5"]), ("expires_at", ["'text'", "x'FF'"]),
        ("char_count", ["'text'", "1.5"]), ("pin_slot", ["'text'", "x'FF'"]), ("manual_rank", ["'text'", "x'FF'"]),
        ("retention_seconds", ["'text'", "x'FF'"]),
        ("redacted", ["NULL", "'text'", "2"]), ("pinned", ["NULL", "'text'", "2"]),
        ("content_hash", ["NULL", "'text'", "5"]), ("canonical_hash", ["'text'", "5"]),
        ("retention_rule", ["'text'", "5"]), ("policy_mac", ["NULL", "'text'", "5"])
    ]

    /// Changes the file below the app. The rebuilt table accepts a NULL everywhere, as a damaged file would.
    private func edit(_ path: String, _ change: (Database) throws -> Void) throws {
        var config = Configuration()
        config.foreignKeysEnabled = false
        try DatabaseQueue(path: path, configuration: config).write(change)
    }

    private func acceptAnyValue(_ path: String) throws {
        try edit(path) { db in
            let table = try XCTUnwrap(String.fetchOne(db, sql: "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'items'"))
            let loose = table.replacingOccurrences(of: " NOT NULL", with: "")
                .replacingOccurrences(of: "CREATE TABLE \"items\"", with: "CREATE TABLE \"loose\"")
            XCTAssertTrue(loose.hasPrefix("CREATE TABLE \"loose\""))
            try db.execute(sql: loose)
            try db.execute(sql: "INSERT INTO loose SELECT * FROM items")
            try db.execute(sql: "DROP TABLE items")
            try db.execute(sql: "ALTER TABLE loose RENAME TO items")
        }
    }

    private func open(_ path: String) throws {
        store = try ClipStore(databasePath: path, crypto: crypto)
        query = HistoryQuery(store: store)
    }

    /// Two records on disk. The first one is read first and is the one to damage.
    private func seed() async throws -> (path: String, bad: UUID, good: UUID) {
        let path = folder.appendingPathComponent("seed.sqlite").path
        try open(path)
        let bad = try await insertTextItem("damaged note", sourceBundleID: "example.notes", sourceAppName: "Synthetic Notes",
                                           capturedAt: now.addingTimeInterval(-2))
        let good = try await insertTextItem("north note", capturedAt: now.addingTimeInterval(-1))
        try acceptAnyValue(path)
        return (path, bad, good)
    }

    private func ignoringDamage(_ body: () async throws -> Void) async throws {
        do { try await body() } catch StoredPolicy.Failure.invalidMetadata {} catch ClipStore.ClearFailure.historyChanged {}
    }

    /// Every read and write that meets a record before its signature was checked.
    private func useEverything(_ bad: UUID, good: UUID, _ label: String) async throws {
        let menu = try await query.recent(limit: 9, now: now)
        XCTAssertEqual(menu.map(\.id), [good], label)
        let entries = try await query.indexableEntries(now: now)
        XCTAssertEqual(entries.map(\.id), [good], label)
        let eligible = try await query.eligibleIndexIDs([bad, good], now: now)
        XCTAssertEqual(eligible, [good], label)
        let deadline = try await query.nextExpiry()
        XCTAssertNil(deadline, label)
        let purged = try await store.purgeExpired(now: now)
        XCTAssertEqual(purged, [], label)
        _ = try await query.count(now: now)
        _ = try await store.capacityCounts()
        _ = try store.unpinnedCount()
        try await ignoringDamage { _ = try await self.store.enforceCapacity(maxItems: 1) }
        try await ignoringDamage { _ = try await self.store.planCapacity(maxItems: 1) }
        for revision in [nil, UUID()] {
            try await ignoringDamage {
                let request = try await self.query.pasteRequest(for: bad, revision: revision, now: self.now)
                XCTAssertNil(request, label)
            }
            try await ignoringDamage { _ = try await self.query.fullPreview(for: bad, revision: revision, now: self.now) }
            try await ignoringDamage { _ = try await self.query.imagePayload(for: bad, revision: revision, now: self.now) }
            try await ignoringDamage {
                let text = try await self.query.revealContentBypassingMask(for: bad, revision: revision, now: self.now)
                XCTAssertNil(text, label)
            }
        }
        let pinned = try await store.setPinned(true, id: good, now: now)
        XCTAssertTrue(pinned, label)
        let plan = try await store.planUnpin(id: good, maxItems: 1, now: now)
        XCTAssertEqual(plan?.removalCount, 0, label)
        _ = try await store.unpin(confirming: XCTUnwrap(plan), now: now)
        try await ignoringDamage {
            let changed = try await self.store.setPinned(true, id: bad, now: self.now)
            XCTAssertFalse(changed, label)
        }
        let left = try await query.recent(limit: 9, now: now)
        XCTAssertEqual(left.map(\.id), [good], "no valid record is lost: \(label)")
    }

    func testEveryDamagedFieldIsListedAsUnreadableAndCanBeDeleted() async throws {
        let (seed, bad, good) = try await seed()
        for (column, values) in Self.columns {
            for (number, value) in values.enumerated() {
                let label = "\(column) = \(value)"
                let path = folder.appendingPathComponent("\(column)-\(number).sqlite").path
                try FileManager.default.copyItem(atPath: seed, toPath: path)
                try edit(path) { db in
                    let new = value.replacingOccurrences(of: "%@", with: column)
                    try db.execute(sql: "UPDATE items SET \(column) = \(new) WHERE id = ?", arguments: [bad.uuidString])
                    XCTAssertEqual(db.changesCount, 1, label)
                }

                XCTAssertNoThrow(try open(path), label)
                let page = try await query.panelPage(order: .display, now: now)
                XCTAssertEqual(page.rows.map(\.id), [good, bad], label)
                XCTAssertEqual(page.rows.last, HistoryRow(damaged: bad), label)
                try await useEverything(bad, good: good, label)

                let found = try await store.cleanupPreview(scope: .init(), now: now, ifCurrent: { true })
                XCTAssertEqual(found.records.filter(\.isDamaged).map(\.id), [bad], label)
                let deleted: Bool
                if number == 0 {
                    let review = try store.reviewCleanup(preview: found, selectedIDs: [bad], ifCurrent: { true })
                    deleted = try await store.commitCleanup(confirming: review, now: now, ifCurrent: { true }).removedIDs == [bad]
                } else {
                    deleted = try await store.deleteDamaged(id: bad)
                }
                XCTAssertTrue(deleted, label)
                let left = try await query.panelPage(order: .display, now: now)
                XCTAssertEqual(left.rows.map(\.id), [good], label)
            }
        }
    }

    func testTheAppStartsWhenTheOnlyRecordHasADamagedField() async throws {
        let (path, bad, good) = try await seed()
        let removed = try await store.delete(id: good)
        XCTAssertTrue(removed)
        for change in ["last_seen_at = NULL", "content_hash = NULL", "pinned = NULL", "policy_mac = 5", "key_id = NULL"] {
            try edit(path) { try $0.execute(sql: "UPDATE items SET \(change)") }
            XCTAssertNoThrow(try open(path), change)
            let page = try await query.panelPage(order: .display, now: now)
            XCTAssertEqual(page.rows, [HistoryRow(damaged: bad)], change)
        }
    }

    /// Such a record is not listed (finding 15 of the audit), but it must not stop the app either.
    func testADamagedIDStopsNothing() async throws {
        let (seed, bad, good) = try await seed()
        for (number, value) in ["NULL", "x'FF'", "5", "'not an id'"].enumerated() {
            let path = folder.appendingPathComponent("id-\(number).sqlite").path
            try FileManager.default.copyItem(atPath: seed, toPath: path)
            try edit(path) { try $0.execute(sql: "UPDATE items SET id = \(value) WHERE id = ?", arguments: [bad.uuidString]) }
            XCTAssertNoThrow(try open(path), value)
            let page = try await query.panelPage(order: .display, now: now)
            XCTAssertEqual(page.rows.map(\.id), [good], value)
            try await useEverything(bad, good: good, "id = \(value)")
            let found = try await store.cleanupPreview(scope: .init(), now: now, ifCurrent: { true })
            XCTAssertEqual(found.records.map(\.id), [good], value)
        }
    }

    func testAMalformedKeyIDDoesNotBlameAnotherKey() async throws {
        let (path, bad, _) = try await seed()
        for change in ["key_id = NULL", "key_id = 'not an id'"] {
            try edit(path) { try $0.execute(sql: "UPDATE items SET source_bundle_id = 'changed', \(change) WHERE id = ?", arguments: [bad.uuidString]) }
            try open(path)
            let recorder = DecryptFailureSummaryRecorder()
            store.setFailureSink { recorder.record($0) }
            _ = try await query.panelPage(order: .display, now: now)
            XCTAssertEqual(recorder.last?.itemIDs, [bad], change)
            XCTAssertEqual(recorder.last?.perClass, [.authFailure: 1], change)
        }
    }

    func testAPayloadColumnOfAnotherTypeIsUnreadableAndACopyRepairsIt() async throws {
        let bytes = Data("north note".utf8)
        let pairs = [(uti: PasteboardUTI.utf8PlainText, payload: bytes)]
        func copy() -> ClipItem {
            ClipItem(contentRefs: [ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
                     primaryType: .text, capturedAt: now, byteSize: bytes.count,
                     contentHash: crypto.mac(CaptureCoordinator.fingerprintInput(pairs)),
                     encryption: EncryptionMetadata(keyID: crypto.keyID))
        }
        let first = copy()
        try await store.insert(first)
        for change in ["nonce = 5", "tag = 1.5", "ciphertext = 5", "ciphertext = 'text'"] {
            try await store.dbQueue.write { try $0.execute(sql: "UPDATE payloads SET \(change)") }
            let broken = try await query.recent(now: now)
            XCTAssertEqual(broken.map(\.unreadable), [true], change)
            let refused = try await query.pasteRequest(for: first.id, now: now)
            XCTAssertNil(refused, change)
            let outcome = try await store.insertOrBump(copy(), now: now)
            XCTAssertNotEqual(outcome, .inserted(purgedExpiredTwin: nil), change)
            let request = try await query.pasteRequest(for: first.id, now: now)
            XCTAssertEqual(request?.plainText, "north note", change)
        }
    }
}
