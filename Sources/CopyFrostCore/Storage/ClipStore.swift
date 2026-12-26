// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import GRDB
import os

/// GRDB's subscript traps on a NULL or a value of another type, so a damaged column would stop the app.
/// These throw instead. Once `StoredPolicy.verify` has passed, the subscript is safe for every column.
extension Row {
    func stored<Value: DatabaseValueConvertible>(_ column: String) throws -> Value? {
        let raw: DatabaseValue = self[column]
        guard !raw.isNull else { return nil }
        // GRDB also converts between text, blobs and numbers. The app never stores a column that way.
        guard let value = Value.fromDatabaseValue(raw), value.databaseValue == raw else {
            throw StoredPolicy.Failure.invalidMetadata
        }
        return value
    }

    func required<Value: DatabaseValueConvertible>(_ column: String) throws -> Value {
        guard let value: Value = try stored(column) else { throw StoredPolicy.Failure.invalidMetadata }
        return value
    }

    /// Nil when the ID itself is damaged.
    var recordID: UUID? {
        guard let text: String = try? stored("id"), let id = UUID(uuidString: text), id.uuidString == text
        else { return nil }
        return id
    }
}

enum StoredPolicy {
    enum Failure: Error { case invalidMetadata, unverifiedHistoryKey }

    // Domain separation and a fixed field order keep this distinct from clipboard fingerprints.
    private static func signature(_ row: Row, crypto: CryptoBox) throws -> Data {
        let id: String = try row.required("id")
        let type: String = try row.required("primary_type")
        let labels: String = try row.required("labels_json")
        let redacted: Bool = try row.required("redacted")
        let pinned: Bool = try row.required("pinned")
        let expiry: Double? = try row.stored("expires_at")
        let count: Int? = try row.stored("char_count")
        let hash: Data = try row.required("content_hash")
        let source: String? = try row.stored("source_bundle_id")
        let lastSeen: Double = try row.required("last_seen_at")
        var fields: [String?] = [
            "CopyFrost.policy.v1", id, type, labels, redacted ? "1" : "0", pinned ? "1" : "0",
            expiry.map { String($0.bitPattern) }, count.map { String($0) },
            hash.base64EncodedString(), source, String(lastSeen.bitPattern)
        ]
        if row.hasColumn("canonical_hash"), let alias: Data = try row.stored("canonical_hash") {
            fields.append(alias.base64EncodedString())
        }
        if row.hasColumn("revision") {
            let revision: String = try row.required("revision")
            let slot: Int? = try row.stored("pin_slot")
            let rank: Int? = try row.stored("manual_rank")
            let duration: Double? = try row.stored("retention_seconds")
            let rule: Data? = try row.stored("retention_rule")
            fields.append(contentsOf: ["CopyFrost.policy.v2", revision])
            for column in ["secret_origin", "prior_type", "file_availability"] {
                fields.append(try row.stored(column))
            }
            fields.append(slot.map { String($0) })
            fields.append(rank.map { String($0) })
            fields.append(duration.map { String($0.bitPattern) })
            fields.append(rule?.base64EncodedString())
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        return crypto.mac(try encoder.encode(fields))
    }

    static func verify(_ row: Row, crypto: CryptoBox) throws {
        guard let tag: Data = try row.stored("policy_mac"), tag == (try signature(row, crypto: crypto))
        else { throw Failure.invalidMetadata }
        // The signature does not cover these columns, but every reader of a verified record uses them.
        let _: Double = try row.required("captured_at")
        let _: Int = try row.required("byte_size")
        let _: String = try row.required("key_id")
        for column in ["source_app_name", "file_name", "mask_head", "mask_tail"] {
            let _: String? = try row.stored(column)
        }
    }

    /// False for a damaged record, which joins `damaged`. Its id is the only field a caller may use.
    static func verified(_ row: Row, crypto: CryptoBox, damaged: inout [DecryptFailureEvent]) throws -> Bool {
        do {
            try verify(row, crypto: crypto)
            return true
        } catch Failure.invalidMetadata {
            guard let id = row.recordID else { return false }
            let keyID = (try? row.stored("key_id") as String?).flatMap(UUID.init(uuidString:))
            // An unreadable key ID does not point at another key.
            let sameKey = (keyID ?? crypto.keyID) == crypto.keyID
            damaged.append(DecryptFailureEvent(
                itemID: id, failureClass: sameKey ? .authFailure : .keyMismatch, uti: "", rowKeyID: keyID
            ))
            return false
        }
    }

    static func sign(_ db: Database, id: String, crypto: CryptoBox) throws {
        guard let row = try Row.fetchOne(db, sql: "SELECT * FROM items WHERE id = ?", arguments: [id])
        else { throw Failure.invalidMetadata }
        if row.hasColumn("revision") {
            try db.execute(sql: "UPDATE items SET revision = ? WHERE id = ?", arguments: [UUID().uuidString, id])
        }
        guard let updated = try Row.fetchOne(db, sql: "SELECT * FROM items WHERE id = ?", arguments: [id])
        else { throw Failure.invalidMetadata }
        let tag = try signature(updated, crypto: crypto)
        try db.execute(sql: "UPDATE items SET policy_mac = ? WHERE id = ?", arguments: [tag, id])
    }

    static func seal(_ value: String?, id: String, side: String, crypto: CryptoBox) throws -> String? {
        guard let value else { return nil }
        let sealed = try crypto.seal(Data(value.utf8), aad: Data("CopyFrost.mask.\(side).\(id)".utf8))
        return (sealed.nonce + sealed.tag + sealed.ciphertext).base64EncodedString()
    }

    static func open(_ value: String?, id: String, side: String, crypto: CryptoBox) -> String? {
        guard let value, let bytes = Data(base64Encoded: value), bytes.count >= 28 else { return nil }
        let payload = SealedPayload(
            ciphertext: Data(bytes.dropFirst(28)), nonce: Data(bytes.prefix(12)),
            tag: Data(bytes[12..<28]), keyID: crypto.keyID
        )
        guard let data = try? crypto.open(payload, aad: Data("CopyFrost.mask.\(side).\(id)".utf8)) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

public final class ClipStore: ClipStoring {
    /// Exposed so read-only consumers (HistoryQuery / panel) share the same configured queue.
    /// Once SQLCipher is wired via `prepareDatabase`, a separate `DatabaseQueue(path:)` would lack the cipher key.
    public let dbQueue: DatabaseQueue
    let crypto: CryptoBox

    /// The migration identifiers that newly applied during this launch's migration, in order.
    /// AppDelegate logs one "Database migrated (vN)" per entry (feature-16); empty on a no-op launch.
    /// A `let` because ClipStore is `Sendable`: it is set once in init and never mutated after.
    public let appliedMigrationsThisLaunch: [String]

    /// Shared with the query that learns about them, so Clean Up shows the same records as unreadable.
    let unreadableImages = UnreadableImages()

    private struct FailureReport {
        var ledger = DecryptFailureLedger()
        var sink: (@Sendable (DecryptFailureSummary) -> Void)?
    }
    private let failures = OSAllocatedUnfairLock(initialState: FailureReport())

    public init(databasePath: String, crypto: CryptoBox) throws {
        var config = Configuration()
        config.prepareDatabase { db in
            // SQLCipher PRAGMA `key` is set here when linked against SQLCipher.
            // try db.execute(sql: "PRAGMA key = '<base64 master key>'")
        }
        let queue = try DatabaseQueue(path: databasePath, configuration: config)
        self.dbQueue = queue
        self.crypto = crypto
        self.appliedMigrationsThisLaunch = try Self.runMigrations(on: queue, crypto: crypto)
    }

    // A key ID is advisory. Legacy stores need one authenticated payload, even if an older row is
    // unreadable. Once v7 has signed the policy, startup can prove continuity without opening clips,
    // unless every record is damaged. Then a payload tells damage from a wrong key.
    private static func verifyContinuity(in db: Database, crypto: CryptoBox, signed: Bool) throws {
        guard try db.tableExists("items"),
              try Int.fetchOne(db, sql: "SELECT 1 FROM items LIMIT 1") != nil else { return }

        if signed {
            let rows = try Row.fetchCursor(db, sql: "SELECT * FROM items")
            while let row = try rows.next() {
                if (try? StoredPolicy.verify(row, crypto: crypto)) != nil { return }
            }
        }
        let rows = try Row.fetchCursor(db, sql: """
            SELECT item_id, uti, ciphertext, nonce, tag FROM payloads
            JOIN items ON items.id = payloads.item_id
            WHERE typeof(ciphertext) = 'blob' AND typeof(nonce) = 'blob' AND typeof(tag) = 'blob'
            ORDER BY payloads.rowid
            """)
        while let row = try rows.next() {
            guard let id: String = row["item_id"], let uti: String = row["uti"],
                  let ciphertext: Data = row["ciphertext"], let nonce: Data = row["nonce"],
                  let tag: Data = row["tag"] else { continue }
            let sealed = SealedPayload(ciphertext: ciphertext, nonce: nonce, tag: tag, keyID: crypto.keyID)
            if (try? crypto.open(sealed, aad: Data((id + uti).utf8))) != nil { return }
        }
        throw StoredPolicy.Failure.unverifiedHistoryKey
    }

    private static func runMigrations(on dbQueue: DatabaseQueue, crypto: CryptoBox) throws -> [String] {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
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
                // nonce/tag are NULL for external `.blob` refs; required for inline ciphertext.
                t.column("nonce", .blob)
                t.column("tag", .blob)
                t.check(sql: "(ciphertext IS NOT NULL AND nonce IS NOT NULL AND tag IS NOT NULL) OR (blob_path IS NOT NULL)")
                t.primaryKey(["item_id", "uti"])
            }
            try db.create(index: "items_captured_at_idx", on: "items", columns: ["captured_at"])
            try db.create(index: "items_pinned_idx", on: "items", columns: ["pinned"])
        }
        // v2: a nullable display name for image/file clips (a screenshot's filename, or a
        // synthesized "Image.png"). Plaintext metadata, same posture as source_app_name.
        migrator.registerMigration("v2") { db in
            try db.alter(table: "items") { t in
                t.add(column: "file_name", .text)
            }
        }
        // v3: the metadata-only activity log (feature-16). Same DB as items/payloads, so SQLCipher
        // (feature-10) encrypts it for free when it lands; until then plaintext at rest is fine
        // because every column is metadata (kind/action/level/category + a content-free message),
        // the same posture as source_app_name and the os.log lines.
        migrator.registerMigration("v3") { db in
            try db.create(table: "app_log") { t in
                t.column("id", .text).primaryKey()
                t.column("timestamp", .double).notNull()
                t.column("level", .text).notNull()
                t.column("category", .text).notNull()
                t.column("source", .text).notNull()
                t.column("kind", .text)        // nullable: notice rows only
                t.column("action", .text)      // nullable: notice .action transitions only
                // Threads a notice's transitions in the Logs view; metadata, never content.
                t.column("notice_id", .text)   // nullable: notice rows only
                t.column("message", .text).notNull()
            }
            // Newest-first reads and the age purge both order/filter by timestamp.
            try db.create(index: "app_log_timestamp_idx", on: "app_log", columns: ["timestamp"])
        }
        // v4: the feature-17 character-count column, same nullable-add shape as v2's file_name.
        // Written at capture from the decoded plain-text representation; NULL for an older row
        // or a clip with no plain-text rep (image-only). Metadata only, read by recent()'s
        // SELECT -- no decrypt.
        migrator.registerMigration("v4") { db in
            try db.alter(table: "items") { t in
                t.add(column: "char_count", .integer)
            }
        }
        // v7 seals the two legacy fragment columns independently.
        migrator.registerMigration("v5") { db in
            try db.alter(table: "items") { t in
                t.add(column: "mask_head", .text)
                t.add(column: "mask_tail", .text)
            }
        }
        // v6: fix-16 C -- both hot recency queries (recent()'s ORDER BY, enforceCapacity's ORDER
        // BY) now read last_seen_at instead of captured_at, and v1 set the precedent by indexing
        // captured_at. Index-only: rewrites no rows, adds no column.
        migrator.registerMigration("v6") { db in
            try db.create(index: "items_last_seen_at_idx", on: "items", columns: ["last_seen_at"])
        }
        migrator.registerMigration("v7") { db in
            try Self.verifyContinuity(in: db, crypto: crypto, signed: false)
            try db.alter(table: "items") { $0.add(column: "policy_mac", .blob) }
            for row in try Row.fetchAll(db, sql: "SELECT id, mask_head, mask_tail FROM items") {
                let id: String = try row.required("id")
                let head = try StoredPolicy.seal(row.stored("mask_head"), id: id, side: "head", crypto: crypto)
                let tail = try StoredPolicy.seal(row.stored("mask_tail"), id: id, side: "tail", crypto: crypto)
                try db.execute(sql: "UPDATE items SET mask_head = ?, mask_tail = ? WHERE id = ?",
                               arguments: [head, tail, id])
                try StoredPolicy.sign(db, id: id, crypto: crypto)
            }
        }
        migrator.registerMigration("v8") { db in
            try HistoryPolicyUpgrade.migrate(db, crypto: crypto)
        }
        migrator.registerMigration("v9") { db in
            try HistoryOrder.migrate(db, crypto: crypto)
        }
        // Capture which identifiers actually ran this launch so AppDelegate can emit a one-line
        // "Database migrated (vN)". DatabaseMigrator does not surface "what I just ran", so diff the
        // applied set across migrate(). `appliedIdentifiers` order is not registration order, so we
        // filter our own ordered list to log newly-applied migrations in registration order.
        let registered = ["v1", "v2", "v3", "v4", "v5", "v6", "v7", "v8", "v9"]
        let before = try dbQueue.read { db in
            let applied = try Set(migrator.appliedIdentifiers(db))
            try verifyContinuity(in: db, crypto: crypto, signed: applied.contains("v7"))
            return applied
        }
        try migrator.migrate(dbQueue)
        let after = try dbQueue.read { try Set(migrator.appliedIdentifiers($0)) }
        return registered.filter { after.contains($0) && !before.contains($0) }
    }

    /// Plain-INSERT primitive. Public because tests seed fixtures through it directly; it is
    /// deliberately NOT on `ClipStoring` (fix-16 B) so the capture seam has exactly one commit
    /// entry point, `insertOrBump`. No `OR REPLACE`: a `content_hash` collision must throw
    /// (`DatabaseError`/`SQLITE_CONSTRAINT`), never silently destroy the existing row.
    public func insert(_ item: ClipItem) async throws {
        try await dbQueue.write { db in
            try self.insertRow(item, file: self.verifiedFileKind(item), in: db)
        }
    }

    private static func admittedDeadline(_ item: ClipItem) throws -> Double? {
        let deadline = item.expiresAt?.timeIntervalSince1970
        guard HistoryQuery.shouldMaskPreview(primaryType: item.primaryType, redacted: item.redacted,
                                             labels: item.classifierLabels), let rule = item.retention else { return deadline }
        guard rule.isValid else { throw StoredPolicy.Failure.invalidMetadata }
        guard let maximum = rule.expiration(from: item.capturedAt) else { return deadline }
        return min(deadline ?? .infinity, maximum.timeIntervalSince1970)
    }

    private func verifiedFileKind(_ item: ClipItem) throws -> StoredFile? {
        guard !item.contentRefs.contains(where: { $0.uti == PasteboardUTI.fileURL }) else {
            throw StoredPolicy.Failure.invalidMetadata
        }
        guard let ref = item.contentRefs.first(where: {
            $0.uti == PasteboardUTI.fileReference || $0.uti == PasteboardUTI.originalFile
        }) else { return nil }
        let kind: StoredFile = ref.uti == PasteboardUTI.fileReference ? .proxy : .original
        guard item.contentRefs.count == 1, case .inline(let bytes) = ref.storage,
              let reference = try? FileReference.decode(bytes),
              kind.fingerprint(reference, crypto: crypto) == item.contentHash,
              FileResolver().availability(of: reference) == .available else {
            throw StoredPolicy.Failure.invalidMetadata
        }
        return kind
    }

    private func insertRow(_ item: ClipItem, file: StoredFile?, in db: Database) throws {
        let protected = HistoryQuery.shouldMaskPreview(primaryType: item.primaryType, redacted: item.redacted,
                                                        labels: item.classifierLabels)
        let labelsJSON = String(
            data: try JSONEncoder().encode(item.classifierLabels.map(\.rawValue).sorted()),
            encoding: .utf8
        ) ?? "[]"

        try db.execute(sql: """
            INSERT INTO items
            (id, captured_at, last_seen_at, expires_at, primary_type, source_bundle_id, source_app_name,
             source_device, pinned, redacted, byte_size, content_hash, labels_json, key_id, cloud_state, file_name,
             char_count, mask_head, mask_tail)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, arguments: [
                item.id.uuidString,
                item.capturedAt.timeIntervalSince1970,
                item.capturedAt.timeIntervalSince1970,
                try Self.admittedDeadline(item),
                item.primaryType.rawValue,
                item.sourceBundleID,
                item.sourceAppName,
                item.sourceDevice.rawValue,
                item.pinned,
                item.redacted,
                item.byteSize,
                item.contentHash,
                labelsJSON,
                item.encryption.keyID.uuidString,
                item.cloudSyncState.rawValue,
                file == nil ? item.fileName : nil,
                item.charCount,
                try StoredPolicy.seal(item.maskHead, id: item.id.uuidString, side: "head", crypto: crypto),
                try StoredPolicy.seal(item.maskTail, id: item.id.uuidString, side: "tail", crypto: crypto)
            ])

        let slot = item.pinned ? try Int.fetchOne(db, sql: "SELECT COALESCE(MAX(pin_slot), -1) + 1 FROM items") : nil
        let rule = try item.retention.map { try JSONEncoder().encode($0) }
        try db.execute(sql: """
            UPDATE items SET pin_slot = ?, secret_origin = ?, retention_seconds = expires_at - captured_at,
                retention_rule = ?, file_availability = ? WHERE id = ?
            """, arguments: [slot, protected ? SecretOrigin.automatic.rawValue : nil, rule,
                              file == .proxy ? FileAvailability.available.rawValue : nil, item.id.uuidString])
        try StoredPolicy.sign(db, id: item.id.uuidString, crypto: crypto)
        for ref in item.contentRefs {
            switch ref.storage {
            case .inline(let plaintext):
                let aad = Data(item.id.uuidString.utf8) + Data(ref.uti.utf8)
                let sealed = try self.crypto.seal(plaintext, aad: aad)
                try db.execute(sql: """
                    INSERT INTO payloads (item_id, uti, byte_size, ciphertext, blob_path, nonce, tag)
                    VALUES (?, ?, ?, ?, NULL, ?, ?)
                    """, arguments: [
                        item.id.uuidString,
                        ref.uti,
                        ref.byteSize,
                        sealed.ciphertext,
                        sealed.nonce,
                        sealed.tag
                    ])
            case .blob:
                // New file references must use the sealed inline representation.
                throw StoredPolicy.Failure.invalidMetadata
            }
        }
    }

    func writeIfCurrent<Result: Sendable>(
        _ ifCurrent: @escaping @Sendable () -> Bool,
        _ write: @escaping @Sendable (Database) throws -> Result
    ) async throws -> Result {
        guard !Task.isCancelled, ifCurrent() else { throw CancellationError() }
        return try await dbQueue.write { db in
            guard !Task.isCancelled, ifCurrent() else { throw CancellationError() }
            let result = try write(db)
            // Throwing here rolls back every mutation, including a replaced twin or OCR sidecar.
            guard !Task.isCancelled, ifCurrent() else { throw CancellationError() }
            return result
        }
    }

    public func insertOrBump(_ item: ClipItem, now: Date) async throws -> InsertOutcome {
        try await insertOrBump(item, now: now, ifCurrent: { true })
    }

    public func insertOrBump(
        _ item: ClipItem, now: Date, ifCurrent: @escaping @Sendable () -> Bool
    ) async throws -> InsertOutcome {
        try await writeIfCurrent(ifCurrent) { db in
            try self.storeCapture(item, now: now, in: db).outcome
        }
    }

    #if DEBUG && COPYFROST_TELEMETRY
    /// The incoming category can differ from a protected twin. Inspect the
    /// authenticated row in the write transaction, before another action can edit it.
    public func insertOrBumpReporting(
        _ item: ClipItem, now: Date, ifCurrent: @escaping @Sendable () -> Bool
    ) async throws -> (outcome: InsertOutcome, eligibleType: PrimaryType?) {
        try await writeIfCurrent(ifCurrent) { db -> (InsertOutcome, PrimaryType?) in
            let result = try self.storeCapture(item, now: now, in: db)
            guard let row = try Row.fetchOne(db, sql: "SELECT * FROM items WHERE id = ?", arguments: [result.id])
            else { return (result.outcome, nil) }
            try StoredPolicy.verify(row, crypto: self.crypto)
            guard !HistoryOrder.protected(row), let type = PrimaryType(rawValue: row["primary_type"]),
                  type != .personalInfo, type != .other, (row["labels_json"] as String) == "[]" else {
                return (result.outcome, nil)
            }
            return (result.outcome, type)
        }
    }
    #endif

    private func storeCapture(_ item: ClipItem, now: Date, in db: Database) throws -> (outcome: InsertOutcome, id: String) {
        let file = try verifiedFileKind(item)
        guard let twin = try Row.fetchOne(
            db,
            sql: """
                SELECT * FROM items WHERE content_hash = ? OR canonical_hash = ?
                ORDER BY (pinned OR expires_at IS NULL OR expires_at >= ?) DESC,
                         (content_hash = ?) DESC, last_seen_at DESC, id LIMIT 1
                """,
            arguments: [item.contentHash, item.contentHash, now.timeIntervalSince1970, item.contentHash]
        ) else {
            try self.insertRow(item, file: file, in: db)
            return (.inserted(purgedExpiredTwin: nil), item.id.uuidString)
        }

        try StoredPolicy.verify(twin, crypto: self.crypto)
        let twinID: String = twin["id"]
        let twinPinned: Bool = twin["pinned"]
        let twinExpiresAt: Double? = twin["expires_at"]
        // Same liveness semantics as HistoryQuery.notExpiredCondition (pinned OR no expiry OR
        // expiry still >= now); the SQL literal can't be reused directly since this three-way
        // branch (live twin / expired twin / no twin) needs the row's content either way, not
        // a filtered SELECT. Pinned exempts a past-expiry twin: pinning is the keep-past-TTL
        // override everywhere else in the app, so a bump honors it here too.
        let twinIsLive = twinPinned || (twinExpiresAt.map { $0 >= now.timeIntervalSince1970 } ?? true)

        if twinIsLive {
            let repaired = try repairPayloads(of: twinID, from: item, in: db)
            if let file {
                // A fresh user copy can restore a moved file's scope. It must still
                // represent the exact same identity, revision and storage form.
                guard let existing = try HistoryQuery.reference(db, row: twin, crypto: crypto, kind: file),
                      file.fingerprint(existing, crypto: crypto) == item.contentHash,
                      case .inline(let bytes) = item.contentRefs[0].storage else {
                    throw StoredPolicy.Failure.invalidMetadata
                }
                try StoredContent.update(db, id: twinID, uti: file.uti, bytes: bytes, crypto: crypto)
                if file == .proxy {
                    try db.execute(sql: "UPDATE items SET file_availability = ? WHERE id = ?",
                                   arguments: [FileAvailability.available.rawValue, twinID])
                }
            }
            let original = PrimaryType(rawValue: twin["primary_type"]) ?? .other
            let previousLabels = HistoryQuery.decodeLabels(twin["labels_json"])
            let labels = previousLabels.union(item.classifierLabels)
            let redacted = (twin["redacted"] as Bool) || item.redacted
            let wasProtected = HistoryQuery.shouldMaskPreview(
                primaryType: original, redacted: twin["redacted"], labels: previousLabels
            )
            let incomingProtected = HistoryQuery.shouldMaskPreview(
                primaryType: item.primaryType, redacted: item.redacted, labels: item.classifierLabels
            )
            let protected = wasProtected || incomingProtected
            let incomingExpiry = try Self.admittedDeadline(item)
            let personal = original == .personalInfo || item.primaryType == .personalInfo || labels.contains(where: { $0.isPII })
            let type: PrimaryType = protected ? .credential : personal ? .personalInfo : item.primaryType
            // A reclassified ordinary clip adopts its newly admitted category and
            // duration together. A retained stronger policy may only shorten.
            let keepStronger = protected || (personal && item.primaryType != .personalInfo)
            let expiry = keepStronger ? [twinExpiresAt, incomingExpiry].compactMap { $0 }.min() : incomingExpiry
            let json = String(decoding: try JSONEncoder().encode(labels.map(\.rawValue).sorted()), as: UTF8.self)
            try db.execute(sql: """
                UPDATE items SET last_seen_at = MAX(last_seen_at, ?), expires_at = ?, primary_type = ?, redacted = ?,
                       labels_json = ?, char_count = ?, mask_head = ?, mask_tail = ?
                 WHERE id = ?
                """, arguments: [
                    now.timeIntervalSince1970, expiry, type.rawValue, redacted, json, item.charCount,
                    try StoredPolicy.seal(item.maskHead, id: twinID, side: "head", crypto: self.crypto),
                    try StoredPolicy.seal(item.maskTail, id: twinID, side: "tail", crypto: self.crypto),
                    twinID
                ])
            let preserveRetention = keepStronger && expiry == twinExpiresAt
            let rule = try item.retention.map { try JSONEncoder().encode($0) }
            try db.execute(sql: """
                UPDATE items SET manual_rank = NULL,
                    retention_seconds = CASE WHEN ? THEN retention_seconds ELSE expires_at - ? END,
                    retention_rule = CASE WHEN ? THEN retention_rule ELSE ? END,
                    secret_origin = CASE WHEN ? THEN 'automatic' ELSE secret_origin END,
                    prior_type = CASE WHEN ? THEN NULL ELSE prior_type END
                WHERE id = ?
                """, arguments: [preserveRetention, item.capturedAt.timeIntervalSince1970, preserveRetention,
                                  rule, incomingProtected, incomingProtected, twinID])
            if incomingProtected, preserveRetention, let retention = item.retention {
                try Self.capSecretLifetime(db, row: twin, retention: retention, now: item.capturedAt)
            }
            try StoredPolicy.sign(db, id: twinID, crypto: self.crypto)
            if incomingProtected && !wasProtected, let id = UUID(uuidString: twinID) {
                return (.protectionChanged(id), twinID)
            }
            if repaired && !protected, let id = UUID(uuidString: twinID) { return (.repaired(id), twinID) }
            return (.bumped, twinID)
        }

        // Expired and unpinned: dead weight, not a keep-past-TTL row. Purge it through the
        // shared delete primitive (payloads cascade) and insert the fresh copy in the SAME
        // transaction, so the caller-visible outcome is atomic: never a moment with both rows
        // present, or neither. `deletedIDs.first` is the twin's id, forwarded so the caller
        // can drop it from the search index.
        let deletedIDs = try self.deleteItems(ids: [twinID], in: db)
        try self.insertRow(item, file: file, in: db)
        return (.inserted(purgedExpiredTwin: deletedIDs.first), item.id.uuidString)
    }

    /// Copying the content of a broken record again restores it. The fingerprint is signed and covers every
    /// format, so a match holds the same bytes as the copy.
    private func repairPayloads(of id: String, from item: ClipItem, in db: Database) throws -> Bool {
        var repaired = false
        for ref in item.contentRefs {
            guard case .inline(let bytes) = ref.storage,
                  try StoredContent.open(db, id: id, uti: ref.uti, crypto: crypto) == nil else { continue }
            try StoredContent.replace(db, id: id, uti: ref.uti, bytes: bytes, crypto: crypto)
            repaired = true
        }
        guard repaired else { return false }
        try db.execute(sql: "UPDATE items SET key_id = ? WHERE id = ?", arguments: [crypto.keyID.uuidString, id])
        if let id = UUID(uuidString: id) { unreadableImages.remove(id) }
        return true
    }

    public func attachOCRText(itemID: UUID, text: String, now: Date = Date()) async throws -> Bool {
        try await attachOCRText(itemID: itemID, text: text, now: now, ifCurrent: { true })
    }

    public func attachOCRText(
        itemID: UUID, text: String, now: Date, ifCurrent: @escaping @Sendable () -> Bool
    ) async throws -> Bool {
        try await writeIfCurrent(ifCurrent) { db in
            // OCR may finish after a user deletes or protects the source image.
            guard let row = try Row.fetchOne(
                db,
                sql: "SELECT * FROM items WHERE id = ? AND \(HistoryQuery.notExpiredCondition)",
                arguments: [itemID.uuidString, now.timeIntervalSince1970]
            ) else { return false }
            try StoredPolicy.verify(row, crypto: self.crypto)
            let primaryType = PrimaryType(rawValue: row["primary_type"]) ?? .other
            let redacted: Bool = row["redacted"]
            let labels = HistoryQuery.decodeLabels(row["labels_json"] ?? "[]")
            guard try StoredFile.kind(db, row: row) == nil,
                  !HistoryQuery.shouldMaskPreview(primaryType: primaryType, redacted: redacted, labels: labels)
            else { return false } // secured mid-OCR: no OCR ciphertext, and (via the return) no index add

            let plaintext = Data(text.utf8)
            // Same AAD discipline as insert(): id + uti, byte-for-byte, or open() throws.
            let aad = Data(itemID.uuidString.utf8) + Data(PasteboardUTI.ocrText.utf8)
            let sealed = try self.crypto.seal(plaintext, aad: aad)
            // OR REPLACE on the (item_id, uti) PK: a re-attach (shouldn't happen in v1,
            // but the task is fire-and-forget) replaces rather than crashing on a
            // constraint violation. items.byte_size is deliberately NOT updated: it
            // records what the user copied; this row carries its own byte_size.
            try db.execute(sql: """
                INSERT OR REPLACE INTO payloads (item_id, uti, byte_size, ciphertext, blob_path, nonce, tag)
                VALUES (?, ?, ?, ?, NULL, ?, ?)
                """, arguments: [
                    itemID.uuidString,
                    PasteboardUTI.ocrText,
                    plaintext.count,
                    sealed.ciphertext,
                    sealed.nonce,
                    sealed.tag
                ])
            try StoredPolicy.sign(db, id: itemID.uuidString, crypto: self.crypto)
            return true
        }
    }

    /// feature-17 R4: purge every stored partial-identification fragment when the user switches
    /// the mask style back to `.hideAll` (`SecretMaskPolicy.purgesStoredFragments` gates the
    /// call). Leaves `char_count` and `primary_type` untouched; a later capture or bump under a
    /// new partial style repopulates naturally. Deliberately NOT on `ClipStoring` -- same
    /// reasoning as `reclassifyAsCredential`: this is an app-level settings reaction, not part of
    /// the capture seam.
    ///
    /// fix-26: returns the row count GRDB's `db.changesCount` reports for the UPDATE, so the
    /// launch reconcile (`SecretMaskPolicy.reconcileStoredFragmentsAtLaunch`) can tell a real
    /// sweep from the every-launch no-op without a second query -- and, since it only counts, can
    /// never leak more than "something changed" into a log line.
    @discardableResult
    public func clearMaskFragments() async throws -> Int {
        try await dbQueue.write { db in
            try db.execute(
                sql: "UPDATE items SET mask_head = NULL, mask_tail = NULL WHERE mask_head IS NOT NULL OR mask_tail IS NOT NULL"
            )
            return db.changesCount
        }
    }

    /// Returns the ids it evicted so the caller can drop them from the in-memory
    /// search index (feature-03). SELECT-then-DELETE inside the one write transaction:
    /// same snapshot, no race; RETURNING was skipped to dodge SQLite-version sensitivity.
    @discardableResult
    public func enforceCapacity(maxItems: Int) async throws -> [UUID] {
        try await evict(over: maxItems, keeping: nil)
    }

    @discardableResult
    public func enforceCapacity(maxItems: Int, keeping: UUID) async throws -> [UUID] {
        try await evict(over: maxItems, keeping: keeping)
    }

    private func evict(over maxItems: Int, keeping: UUID?) async throws -> [UUID] {
        guard maxItems > 0 else { return [] }
        return try await dbQueue.write { db in
            guard try Int.fetchOne(
                db, sql: "SELECT 1 FROM items WHERE pinned = 0 LIMIT 1 OFFSET ?", arguments: [maxItems]
            ) != nil else { return [] }
            // A forged pin or recency on a survivor can displace an unrelated, valid victim.
            let rows = try Row.fetchCursor(db, sql: "SELECT * FROM items ORDER BY last_seen_at, id")
            var unpinned: [String] = []
            while let row = try rows.next() {
                try StoredPolicy.verify(row, crypto: self.crypto)
                if !(row["pinned"] as Bool) { unpinned.append(row["id"]) }
            }
            // With the clock set back, the record just inserted sorts as the oldest.
            let excess = max(0, unpinned.count - maxItems)
            let victims = unpinned.filter { $0 != keeping?.uuidString }.prefix(excess)
            return try self.deleteItems(ids: Array(victims), in: db)
        }
    }

    /// Returns the ids it purged so the caller can drop them from the in-memory
    /// search index (feature-03). SELECT-then-DELETE inside the one write transaction.
    /// A record that fails its signature check stays, because a forged pin or deadline must never
    /// authorize a purge. It is reported and does not keep the other expired records on disk.
    @discardableResult
    public func purgeExpired(now: Date = Date()) async throws -> [UUID] {
        let (removed, damaged) = try await dbQueue.write { db -> ([UUID], [DecryptFailureEvent]) in
            let rows = try Row.fetchCursor(
                db,
                sql: "SELECT * FROM items WHERE pinned = 0 AND expires_at IS NOT NULL AND expires_at < ?",
                arguments: [now.timeIntervalSince1970]
            )
            var valid: [String] = []
            var damaged: [DecryptFailureEvent] = []
            while let row = try rows.next() {
                if try StoredPolicy.verified(row, crypto: self.crypto, damaged: &damaged) { valid.append(row["id"]) }
            }
            return (try self.deleteItems(ids: valid, in: db), damaged)
        }
        report(damaged)
        return removed
    }

    /// The store's half of `HistoryQuery.setFailureSink`, with the same rules: each record once per
    /// session, and nothing counts as reported while there is no sink.
    public func setFailureSink(_ sink: @escaping @Sendable (DecryptFailureSummary) -> Void) {
        failures.withLock { $0.sink = sink }
    }

    func report(_ events: [DecryptFailureEvent]) {
        let keyID = crypto.keyID
        let (sink, summary) = failures.withLock { state -> ((@Sendable (DecryptFailureSummary) -> Void)?, DecryptFailureSummary?) in
            guard state.sink != nil else { return (nil, nil) }
            let new = state.ledger.record(events)
            return (state.sink, .build(newEvents: new, newStaleKeyIDs: [], activeKeyID: keyID))
        }
        if let sink, let summary { sink(summary) }
    }

    /// An incomplete batch must roll back the caller's entire write transaction.
    func deleteItems(ids: [String], in db: Database) throws -> [UUID] {
        guard !ids.isEmpty else { return [] }
        // A forged pin or deadline must never authorize a purge. Bound SQL variables for large clears.
        for start in stride(from: 0, to: ids.count, by: 500) {
            let batch = Array(ids[start..<min(start + 500, ids.count)])
            let predicate = "id IN (\(batch.map { _ in "?" }.joined(separator: ",")))"
            let arguments = StatementArguments(batch)
            let rows = try Row.fetchAll(db, sql: "SELECT * FROM items WHERE \(predicate)", arguments: arguments)
            guard rows.count == batch.count else { throw ClearFailure.historyChanged }
            for row in rows {
                try StoredPolicy.verify(row, crypto: crypto)
            }
            try db.execute(sql: "DELETE FROM items WHERE \(predicate)", arguments: arguments)
            guard db.changesCount == batch.count else { throw ClearFailure.historyChanged }
        }
        return ids.compactMap(UUID.init(uuidString:))
    }

    public enum ClearFailure: Error { case historyChanged }

    @discardableResult
    public func deleteAll(preservePinned: Bool) async throws -> [UUID] {
        try await dbQueue.write { db in
            let sql = preservePinned ? "SELECT id FROM items WHERE pinned = 0" : "SELECT id FROM items"
            return try self.deleteItems(ids: String.fetchAll(db, sql: sql), in: db)
        }
    }

    @discardableResult
    public func delete(
        id: UUID, expectedRevision: UUID? = nil, ifCurrent: @escaping @Sendable () -> Bool = { true }
    ) async throws -> Bool {
        try await writeIfCurrent(ifCurrent) { db in
            if let expectedRevision {
                guard let row = try Row.fetchOne(db, sql: "SELECT * FROM items WHERE id = ? AND revision = ?",
                                                 arguments: [id.uuidString, expectedRevision.uuidString]) else { return false }
                try StoredPolicy.verify(row, crypto: self.crypto)
            }
            try db.execute(sql: "DELETE FROM items WHERE id = ?", arguments: [id.uuidString])
            return db.changesCount > 0
        }
    }

    /// The only way out for a record that fails its signature check. A record that verifies stays.
    public func deleteDamaged(
        id: UUID, ifCurrent: @escaping @Sendable () -> Bool = { true }
    ) async throws -> Bool {
        try await writeIfCurrent(ifCurrent) { try self.removeDamaged(id, in: $0) }
    }

    func removeDamaged(_ id: UUID, in db: Database) throws -> Bool {
        var damaged: [DecryptFailureEvent] = []
        guard let row = try Row.fetchOne(db, sql: "SELECT * FROM items WHERE id = ?", arguments: [id.uuidString]),
              try !StoredPolicy.verified(row, crypto: crypto, damaged: &damaged) else { return false }
        try db.execute(sql: "DELETE FROM items WHERE id = ?", arguments: [id.uuidString])
        return db.changesCount == 1
    }

    @discardableResult
    public func setPinned(
        _ pinned: Bool, id: UUID, now: Date? = nil, ifCurrent: @escaping @Sendable () -> Bool = { true }
    ) async throws -> Bool {
        let instant = now ?? Date()
        return try await writeIfCurrent(ifCurrent) { db in
            let order = try HistoryOrder(db, now: instant, crypto: self.crypto)
            guard let item = order.entries.first(where: { $0.id == id.uuidString }) else { return false }
            guard item.pinned != pinned else { return true }
            if pinned {
                try db.execute(sql: "UPDATE items SET pinned = 1, pin_slot = ? WHERE id = ?", arguments: [item.slot, id.uuidString])
                try StoredPolicy.sign(db, id: id.uuidString, crypto: self.crypto)
            } else {
                try order.releasePin(id.uuidString, in: db, crypto: self.crypto)
            }
            try db.execute(sql: "UPDATE history_order SET manual = 0")
            return true
        }
    }

    @discardableResult
    public func setExpiry(
        _ expiresAt: Date?, id: UUID, now: Date? = nil, retention: TTLOption? = nil,
        ifCurrent: @escaping @Sendable () -> Bool = { true }
    ) async throws -> Bool {
        let instant = now ?? Date()
        let rule = try retention.map { try JSONEncoder().encode($0) }
        return try await updateLive(id, now: instant, ifCurrent: ifCurrent) { db in
            try db.execute(sql: """
                UPDATE items SET expires_at = ?, retention_seconds = ?, retention_rule = ? WHERE id = ?
                """, arguments: [expiresAt?.timeIntervalSince1970, expiresAt?.timeIntervalSince(instant), rule, id.uuidString])
        }
    }

    private func updateLive(
        _ id: UUID, now: Date?, ifCurrent: @escaping @Sendable () -> Bool,
        change: @Sendable @escaping (Database) throws -> Void
    ) async throws -> Bool {
        try await writeIfCurrent(ifCurrent) { db in
            guard let row = try Row.fetchOne(
                db, sql: "SELECT * FROM items WHERE id = ? AND \(HistoryQuery.notExpiredCondition)",
                arguments: [id.uuidString, (now ?? Date()).timeIntervalSince1970]
            ) else { return false }
            try StoredPolicy.verify(row, crypto: self.crypto)
            try change(db)
            try StoredPolicy.sign(db, id: id.uuidString, crypto: self.crypto)
            return true
        }
    }

    /// Shorten both the current deadline and the duration used on future authorized
    /// pastes. A pin suspends enforcement without discarding either value.
    static func capSecretLifetime(
        _ db: Database, row: Row, retention: TTLOption, now: Date
    ) throws {
        guard retention.isValid else { throw StoredPolicy.Failure.invalidMetadata }
        guard let duration = retention.ttl(from: now) else { return }
        guard duration > 0, duration.isFinite else { throw StoredPolicy.Failure.invalidMetadata }
        let existing: Double? = row["expires_at"]
        let deadline = min(existing ?? .infinity, now.timeIntervalSince1970 + duration)
        let previous: Double?
        if let encoded: Data = row["retention_rule"] {
            previous = try JSONDecoder().decode(TTLOption.self, from: encoded).ttl(from: now)
        } else {
            previous = row["retention_seconds"]
        }
        let replace = previous.map { $0 <= 0 || duration <= $0 } ?? true
        let rule = try JSONEncoder().encode(retention)
        let id: String = row["id"]
        try db.execute(sql: """
            UPDATE items SET expires_at = ?,
                retention_seconds = CASE WHEN ? THEN ? ELSE retention_seconds END,
                retention_rule = CASE WHEN ? THEN ? ELSE retention_rule END WHERE id = ?
            """, arguments: [deadline, replace, duration, replace, rule, id])
    }

    /// The original category, retention and optional mask fragments are committed
    /// together. Existing payloads and keyed content identity stay unchanged.
    public func reclassifyAsCredential(
        id: UUID, style: SecretMaskStyle = .hideAll, now: Date = Date(),
        revision: UUID? = nil, secretRetention: TTLOption = .minutes(10),
        ifCurrent: @escaping @Sendable () -> Bool = { true }
    ) async throws -> Bool {
        try await writeIfCurrent(ifCurrent) { db in
            guard let row = try Row.fetchOne(
                db,
                sql: "SELECT * FROM items WHERE id = ? AND \(HistoryQuery.notExpiredCondition)",
                arguments: [id.uuidString, now.timeIntervalSince1970]
            ) else { return false }                                   // gone or expired (purged/deleted/past TTL)
            try StoredPolicy.verify(row, crypto: self.crypto)
            let primaryType = PrimaryType(rawValue: row["primary_type"]) ?? .other
            guard primaryType != .credential else { return false }
            if let revision, (row["revision"] as String?) != revision.uuidString { return false }
            try Self.capSecretLifetime(db, row: row, retention: secretRetention, now: now)

            let charCountIsNull = (row["char_count"] as Int?) == nil
            let maskColumnsAreNull = (row["mask_head"] as String?) == nil && (row["mask_tail"] as String?) == nil
            let needsDecrypt = charCountIsNull || (style != .hideAll && maskColumnsAreNull)

            var newCharCount: Int?
            var fragments: MaskFragments?
            if needsDecrypt {
                // The 140-char whitespace-collapsed preview is NOT a valid source (it lies for
                // long or multiline text), so this reuses the canonical decryptPreviewText, the
                // SAME transient decrypt char_count's own backfill already relied on.
                let text = HistoryQuery.decryptPreviewText(db: db, itemID: id, crypto: self.crypto)
                newCharCount = text?.count
                fragments = text.flatMap { SecretMaskPolicy.storedFragments(text: $0, style: style) }
            }

            try db.execute(
                sql: """
                    UPDATE items SET prior_type = CASE WHEN secret_origin IS NULL THEN primary_type ELSE prior_type END,
                        secret_origin = COALESCE(secret_origin, 'manual'), primary_type = ?,
                        char_count = COALESCE(char_count, ?),
                        mask_head = COALESCE(mask_head, ?),
                        mask_tail = COALESCE(mask_tail, ?)
                     WHERE id = ?
                    """,
                arguments: [
                    PrimaryType.credential.rawValue, newCharCount,
                    try StoredPolicy.seal(fragments?.head, id: id.uuidString, side: "head", crypto: self.crypto),
                    try StoredPolicy.seal(fragments?.tail, id: id.uuidString, side: "tail", crypto: self.crypto),
                    id.uuidString
                ]
            )
            try StoredPolicy.sign(db, id: id.uuidString, crypto: self.crypto)
            return true
        }
    }
}
