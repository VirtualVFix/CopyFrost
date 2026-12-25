// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import CryptoKit
import GRDB
@testable import CopyNestCore

/// Copying the same content again must restore a record whose payload no longer opens.
final class DamagedRecordRepairTests: ClipStoreTestCase {
    private let now = Date(timeIntervalSince1970: 1_750_000_000)
    private let broken = "UPDATE payloads SET tag = zeroblob(16)"

    private func item(_ pairs: [(uti: String, payload: Data)], type: PrimaryType = .text, capturedAt: Date? = nil,
                      expiresAt: Date? = nil) -> ClipItem {
        ClipItem(
            contentRefs: pairs.map { ContentRef(uti: $0.uti, storage: .inline($0.payload), byteSize: $0.payload.count) },
            primaryType: type, capturedAt: capturedAt ?? now, expiresAt: expiresAt,
            byteSize: pairs.reduce(0) { $0 + $1.payload.count },
            contentHash: crypto.mac(CaptureCoordinator.fingerprintInput(pairs)),
            encryption: EncryptionMetadata(keyID: crypto.keyID))
    }

    private func text(_ value: String) -> [(uti: String, payload: Data)] {
        [(PasteboardUTI.utf8PlainText, Data(value.utf8))]
    }

    private func execute(_ sql: String, _ arguments: StatementArguments = []) async throws {
        try await store.dbQueue.write { try $0.execute(sql: sql, arguments: arguments) }
    }

    private func ciphertexts() async throws -> [String: Data] {
        try await store.dbQueue.read { db in
            try Dictionary(uniqueKeysWithValues: Row.fetchAll(db, sql: "SELECT uti, ciphertext FROM payloads")
                .map { ($0["uti"] as String, $0["ciphertext"] as Data) })
        }
    }

    private func onlyRow(line: UInt = #line) async throws -> HistoryRow {
        let page = try await query.panelPage(order: .display, now: now)
        XCTAssertEqual(page.total, 1, "one record", line: line)
        return try XCTUnwrap(page.rows.first, line: line)
    }

    /// The expected values were computed outside the app and also match the code before the checked reads.
    func testAValidRecordKeepsItsSignature() async throws {
        let box = CryptoBox(key: SymmetricKey(data: Data(0..<32)), keyID: UUID())
        let hash = Data(0..<32)
        let id = "5E0C1D2A-0000-4000-8000-000000000001", revision = "5E0C1D2A-0000-4000-8000-000000000002"
        let full = try XCTUnwrap(Data(hex: "4a6459f26356a23f0c840772a0c258bc57fe06e8a43411e23a4507b857f1a8dc"))
        let sparse = try XCTUnwrap(Data(hex: "1f437603d9153dbc5d66ba2216475f91f98f14e317fdad7b8f6ac2f9aa2cbd90"))
        let v7 = try XCTUnwrap(Data(hex: "7b9c533d82e0fd67f6ae2b207ed48e0e582275365fa0e3e646ebfebdf608f252"))

        func check(_ values: [String: (any DatabaseValueConvertible)?], _ tag: Data, line: UInt = #line) async throws {
            let columns = values.keys.sorted()
            let arguments = StatementArguments(columns.map { values[$0] ?? nil })
            try await store.dbQueue.write { db in
                try db.execute(sql: """
                    INSERT INTO items (policy_mac, source_device, cloud_state, \(columns.joined(separator: ", ")))
                    VALUES (x'\(tag.map { String(format: "%02x", $0) }.joined())', 'thisMac', 'local',
                            \(columns.map { _ in "?" }.joined(separator: ", ")))
                    """, arguments: arguments)
                let row = try XCTUnwrap(Row.fetchOne(db, sql: "SELECT * FROM items"))
                XCTAssertNoThrow(try StoredPolicy.verify(row, crypto: box), line: line)
                let cursor = try Row.fetchCursor(db, sql: "SELECT * FROM items")
                while let row = try cursor.next() {
                    XCTAssertNoThrow(try StoredPolicy.verify(row, crypto: box), line: line)
                }
                try db.execute(sql: "DELETE FROM items")
            }
        }

        try await check([
            "id": id, "primary_type": "code", "labels_json": #"["email"]"#, "redacted": false, "pinned": true,
            "expires_at": 1_750_000_060.25, "char_count": 14, "content_hash": hash, "source_bundle_id": "example.notes/ä",
            "last_seen_at": 1_750_000_000.5, "canonical_hash": Data(repeating: 0xff, count: 32), "revision": revision,
            "secret_origin": "manual", "prior_type": "text", "file_availability": "available", "pin_slot": 3,
            "manual_rank": 7, "retention_seconds": 60.25, "retention_rule": Data(#"{"a":1}"#.utf8),
            "captured_at": 1.0, "byte_size": 1, "key_id": "k", "source_app_name": "Notes", "file_name": "a.txt"
        ], full)
        let bare: [String: (any DatabaseValueConvertible)?] = [
            "id": id, "primary_type": "text", "labels_json": "[]", "redacted": true, "pinned": false,
            "content_hash": hash, "last_seen_at": 1_750_000_000.0, "captured_at": 1.0, "byte_size": 1, "key_id": "k"
        ]
        try await check(bare.merging(["revision": revision]) { $1 }, sparse)

        // Before v8 and v9 the table had neither the alias nor the signed fields after it.
        let old = Row(bare.merging(["policy_mac": v7, "expires_at": nil, "char_count": nil, "source_bundle_id": nil,
                                    "source_app_name": nil, "file_name": nil, "mask_head": nil, "mask_tail": nil]) { $1 })
        XCTAssertNoThrow(try StoredPolicy.verify(old, crypto: box))
    }

    func testCopyingTheTextAgainMakesTheRecordReadableAndKeepsPinAndDeadline() async throws {
        let deadline = now.addingTimeInterval(600)
        let foreign = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let first = item(text("north note"), capturedAt: now.addingTimeInterval(-60), expiresAt: deadline)
        try await store.insert(first)
        try await store.setPinned(true, id: first.id, now: now)
        let sealed = try foreign.seal(Data("north note".utf8), aad: Data((first.id.uuidString + PasteboardUTI.utf8PlainText).utf8))

        let damages: [(String, StatementArguments)] = [
            (broken, []),
            ("DELETE FROM payloads", []),
            ("UPDATE payloads SET ciphertext = ?, nonce = ?, tag = ?", [sealed.ciphertext, sealed.nonce, sealed.tag])
        ]
        for (sql, arguments) in damages {
            try await execute(sql, arguments)
            try await execute("UPDATE items SET key_id = ?", [foreign.keyID.uuidString])
            let before = try await onlyRow()
            XCTAssertNotEqual(before.preview, "north note", sql)

            let outcome = try await store.insertOrBump(item(text("north note"), expiresAt: deadline), now: now)
            if case .inserted = outcome { XCTFail("The matching record is the one to repair") }
            let row = try await onlyRow()
            XCTAssertEqual(row.id, first.id, sql)
            XCTAssertEqual(row.preview, "north note", sql)
            XCTAssertFalse(row.unreadable, sql)
            XCTAssertTrue(row.pinned, sql)
            XCTAssertEqual(row.expiresAt, deadline, sql)
            let request = try await query.pasteRequest(for: first.id, now: now)
            XCTAssertEqual(request?.plainText, "north note", sql)
            let keyID = try await store.dbQueue.read { try String.fetchOne($0, sql: "SELECT key_id FROM items") }
            XCTAssertEqual(keyID, crypto.keyID.uuidString, "every payload opens with this key now")
        }
    }

    func testCopyingTheImageAgainMakesTheRecordReadableInTheSameSession() async throws {
        let png = [(uti: PasteboardUTI.png, payload: Data([1, 2, 3]))]
        let first = item(png, type: .image, capturedAt: now.addingTimeInterval(-60))
        try await store.insert(first)
        try await execute(broken)
        let missing = try await query.imagePayload(for: first.id, now: now)
        XCTAssertNil(missing)
        let before = try await onlyRow()
        XCTAssertTrue(before.unreadable, "the failed thumbnail marks the row")

        _ = try await store.insertOrBump(item(png, type: .image), now: now)
        let row = try await onlyRow()
        XCTAssertEqual(row.id, first.id)
        XCTAssertFalse(row.unreadable, "the thumbnail is worth another try")
        let bytes = try await query.imagePayload(for: first.id, now: now)
        XCTAssertEqual(bytes, png[0].payload)
        let cleanUp = try await store.cleanupPreview(scope: .init(), now: now, ifCurrent: { true })
        XCTAssertEqual(cleanUp.records.map(\.unreadable), [false])
    }

    func testOnlyTheBrokenFormatIsWrittenAndTheFormatsKeepTheirOrder() async throws {
        let pairs = [(uti: PasteboardUTI.png, payload: Data([1, 2, 3])), (uti: PasteboardUTI.tiff, payload: Data([4, 5, 6]))]
        let first = item(pairs, type: .image, capturedAt: now.addingTimeInterval(-60))
        try await store.insert(first)
        try await execute(broken + " WHERE uti = ?", [PasteboardUTI.png])
        let before = try await ciphertexts()

        _ = try await store.insertOrBump(item(pairs, type: .image), now: now)
        let after = try await ciphertexts()
        XCTAssertEqual(after[PasteboardUTI.tiff], before[PasteboardUTI.tiff], "an intact format is never sealed again")
        XCTAssertNotEqual(after[PasteboardUTI.png], before[PasteboardUTI.png])
        let order = try await store.dbQueue.read { try String.fetchAll($0, sql: "SELECT uti FROM payloads ORDER BY rowid") }
        XCTAssertEqual(order, pairs.map(\.uti))
        let request = try await query.pasteRequest(for: first.id, now: now)
        XCTAssertEqual(request?.formats.count, 2)
    }

    func testARepairedSecretStaysProtected() async throws {
        let deadline = now.addingTimeInterval(60)
        let first = item(text("synthetic secret"), type: .credential, capturedAt: now.addingTimeInterval(-60), expiresAt: deadline)
        try await store.insert(first)
        try await execute(broken)

        let outcome = try await store.insertOrBump(item(text("synthetic secret"), expiresAt: now.addingTimeInterval(3600)), now: now)
        XCTAssertEqual(outcome, .bumped, "nothing here asks for an index entry")
        let row = try await onlyRow()
        XCTAssertEqual(row.id, first.id)
        XCTAssertTrue(row.isProtected && row.preview.isEmpty)
        XCTAssertEqual(row.expiresAt, deadline)
        let entries = try await query.indexableEntries(now: now)
        XCTAssertTrue(entries.isEmpty)
        let revealed = try await query.revealContentBypassingMask(for: first.id, now: now)
        XCTAssertEqual(revealed, "synthetic secret")
    }

    func testADamagedSignatureStillRefusesTheCopy() async throws {
        let first = item(text("north note"), capturedAt: now.addingTimeInterval(-60))
        try await store.insert(first)
        try await execute(broken)
        try await execute("UPDATE items SET source_bundle_id = 'changed'")
        let before = try await ciphertexts()
        do {
            _ = try await store.insertOrBump(item(text("north note")), now: now)
            XCTFail("A record that fails its signature check must not be written")
        } catch StoredPolicy.Failure.invalidMetadata {}
        let after = try await ciphertexts()
        XCTAssertEqual(after, before)
        let row = try await onlyRow()
        XCTAssertEqual(row, HistoryRow(damaged: first.id))
    }

    func testCopyingTheFileAgainRestoresItsReference() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        try Data("fixture".utf8).write(to: file)
        addTeardownBlock { try? FileManager.default.removeItem(at: file) }
        let reference = try FileResolver().capture(file)
        let bytes = try reference.encoded()
        func copy() -> ClipItem {
            ClipItem(contentRefs: [ContentRef(uti: PasteboardUTI.fileReference, storage: .inline(bytes), byteSize: bytes.count)],
                     primaryType: reference.primaryType, capturedAt: now, byteSize: bytes.count,
                     contentHash: reference.fingerprint(using: crypto), encryption: EncryptionMetadata(keyID: crypto.keyID))
        }
        let first = copy()
        try await store.insert(first)
        try await execute(broken)
        let lost = try await query.pasteRequest(for: first.id, now: now)
        XCTAssertNil(lost)

        _ = try await store.insertOrBump(copy(), now: now)
        let row = try await onlyRow()
        XCTAssertEqual(row.id, first.id)
        XCTAssertTrue(row.isProxy)
        let request = try await query.pasteRequest(for: first.id, now: now)
        XCTAssertNotNil(request?.fileReference)
    }

    func testSearchFindsTheRepairedRecordWithoutARebuild() async throws {
        let index = SearchIndex(query: query)
        let reader = try XCTUnwrap(query)
        let coordinator = CaptureCoordinator(settings: .default, store: store, classifier: Classifier(), crypto: crypto, indexer: index)
        func copy(_ value: String, _ change: Int) async {
            await coordinator.handle(snapshot: InMemoryPasteboardSnapshot(
                changeCount: change, payload: [PasteboardUTI.utf8PlainText: Data(value.utf8)]
            ), sourceBundleID: nil, sourceAppName: nil)
        }
        await copy("northern lights", 1)
        try await execute(broken)
        await index.rebuildIfNeeded { try await reader.indexableEntries() }
        let before = await index.matchingIDs(for: "northern")
        XCTAssertEqual(before, [])

        await copy("northern lights", 2)
        let rows = try await query.recent()
        XCTAssertEqual(rows.map(\.preview), ["northern lights"])
        let after = await index.matchingIDs(for: "northern")
        XCTAssertEqual(after, Set(rows.map(\.id)))
    }
}

private extension Data {
    init?(hex: String) {
        let digits = Array(hex)
        let bytes = stride(from: 0, to: digits.count, by: 2).map { UInt8(String(digits[$0..<$0 + 2]), radix: 16) }
        guard !bytes.contains(nil) else { return nil }
        self.init(bytes.compactMap { $0 })
    }
}
