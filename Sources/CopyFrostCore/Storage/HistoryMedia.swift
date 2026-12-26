// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import GRDB

public enum HistoryMedia: Sendable {
    case original(FileReference)
    case inline(uti: String, data: Data)
    case proxy(FileReference)
}

/// The payload type is authenticated as associated data. An old URL is never
/// upgraded by inspecting the file that happens to occupy its path today.
enum StoredFile: Equatable, Sendable {
    case proxy, original, legacy

    var uti: String {
        switch self {
        case .proxy: PasteboardUTI.fileReference
        case .original: PasteboardUTI.originalFile
        case .legacy: PasteboardUTI.fileURL
        }
    }

    func fingerprint(_ reference: FileReference, crypto: CryptoBox) -> Data {
        self == .original ? reference.originalFingerprint(using: crypto) : reference.fingerprint(using: crypto)
    }

    static func kind(_ db: Database, row: Row) throws -> Self? {
        if (row["file_availability"] as String?) != nil { return .proxy }
        let id: String = row["id"]
        let types = try String.fetchAll(db, sql: """
            SELECT uti FROM payloads WHERE item_id = ? AND uti IN (?, ?, ?)
            """, arguments: [id, PasteboardUTI.originalFile, PasteboardUTI.fileURL, PasteboardUTI.fileReference])
        guard !types.isEmpty else { return nil }
        return types == [PasteboardUTI.originalFile] ? .original : .legacy
    }
}

extension SealedPayload {
    /// Nil without inline content. A column of another type becomes empty data, which fails to open like
    /// any damaged payload, where GRDB's subscript would trap.
    init?(stored row: Row, keyID: UUID) {
        func bytes(_ column: String) -> Data? {
            let raw: DatabaseValue = row[column]
            guard case .blob(let data) = raw.storage else { return raw.isNull ? nil : Data() }
            return data
        }
        guard let ciphertext = bytes("ciphertext"), let nonce = bytes("nonce"), let tag = bytes("tag")
        else { return nil }
        self.init(ciphertext: ciphertext, nonce: nonce, tag: tag, keyID: keyID)
    }
}

enum StoredContent {
    static func current(_ db: Database, id: UUID, revision: UUID, now: Date, crypto: CryptoBox) throws -> Row? {
        guard let row = try Row.fetchOne(db, sql: """
            SELECT * FROM items WHERE id = ? AND revision = ? AND \(HistoryQuery.notExpiredCondition)
            """, arguments: [id.uuidString, revision.uuidString, now.timeIntervalSince1970]) else { return nil }
        try StoredPolicy.verify(row, crypto: crypto)
        return row
    }

    static func open(_ db: Database, id: String, uti: String, crypto: CryptoBox) throws -> Data? {
        guard let row = try Row.fetchOne(db, sql: """
            SELECT ciphertext, nonce, tag FROM payloads WHERE item_id = ? AND uti = ?
            """, arguments: [id, uti]),
              let payload = SealedPayload(stored: row, keyID: crypto.keyID) else { return nil }
        return try? crypto.open(payload, aad: Data((id + uti).utf8))
    }

    static func update(_ db: Database, id: String, uti: String, bytes: Data, crypto: CryptoBox) throws {
        let sealed = try crypto.seal(bytes, aad: Data((id + uti).utf8))
        try db.execute(sql: """
            UPDATE payloads SET ciphertext = ?, nonce = ?, tag = ?, byte_size = ?
            WHERE item_id = ? AND uti = ? AND blob_path IS NULL
            """, arguments: [sealed.ciphertext, sealed.nonce, sealed.tag, bytes.count, id, uti])
        guard db.changesCount == 1 else { throw StoredPolicy.Failure.invalidMetadata }
    }

    /// Unlike `update`, also restores a missing payload row. An existing one keeps its place among the formats.
    static func replace(_ db: Database, id: String, uti: String, bytes: Data, crypto: CryptoBox) throws {
        let sealed = try crypto.seal(bytes, aad: Data((id + uti).utf8))
        try db.execute(sql: """
            INSERT INTO payloads (item_id, uti, byte_size, ciphertext, blob_path, nonce, tag) VALUES (?, ?, ?, ?, NULL, ?, ?)
            ON CONFLICT (item_id, uti) DO UPDATE SET byte_size = excluded.byte_size, ciphertext = excluded.ciphertext,
                blob_path = NULL, nonce = excluded.nonce, tag = excluded.tag
            """, arguments: [id, uti, bytes.count, sealed.ciphertext, sealed.nonce, sealed.tag])
    }
}

extension HistoryQuery {
    static func reference(_ db: Database, row: Row, crypto: CryptoBox, kind: StoredFile = .proxy) throws -> FileReference? {
        let id: String = row["id"]
        guard kind != .legacy, ((row["file_availability"] as String?) != nil) == (kind == .proxy),
              try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM payloads WHERE item_id = ?", arguments: [id]) == 1,
              let bytes = try StoredContent.open(db, id: id, uti: kind.uti, crypto: crypto),
              let ref = try? FileReference.decode(bytes),
              kind.fingerprint(ref, crypto: crypto) == (row["content_hash"] as Data) else { return nil }
        return ref
    }

    /// The authorized resolver also needs to check references previously marked unavailable.
    public func fileReference(for id: UUID, revision: UUID, now: Date = Date()) async throws -> FileReference? {
        try await dbQueue.read { db in
            guard let row = try StoredContent.current(db, id: id, revision: revision, now: now, crypto: crypto),
                  !HistoryOrder.protected(row) else { return nil }
            return try Self.reference(db, row: row, crypto: crypto)
        }
    }

    public func mediaPreview(for id: UUID, revision: UUID, now: Date = Date()) async throws -> HistoryMedia? {
        let media = try await dbQueue.read { db -> HistoryMedia? in
            guard let row = try StoredContent.current(db, id: id, revision: revision, now: now, crypto: crypto),
                  !HistoryOrder.protected(row), ClipStore.available(row) else { return nil }
            if let kind = try StoredFile.kind(db, row: row) {
                guard let ref = try Self.reference(db, row: row, crypto: crypto, kind: kind),
                      FileResolver().availability(of: ref) == .available else { return nil }
                return kind == .proxy ? .proxy(ref) : .original(ref)
            }
            let types = try String.fetchAll(db, sql: "SELECT uti FROM payloads WHERE item_id = ? ORDER BY rowid",
                                            arguments: [id.uuidString])
            for uti in types where uti == PasteboardUTI.pdf || PasteboardUTI.mediaType(for: uti) != nil {
                if let bytes = try StoredContent.open(db, id: id.uuidString, uti: uti, crypto: crypto), !bytes.isEmpty {
                    return .inline(uti: uti, data: bytes)
                }
            }
            return nil
        }
        // This read does not say why it found nothing. The image read reports a damaged picture and remembers it.
        if media == nil { _ = try? await imagePayload(for: id, revision: revision, now: now) }
        return media
    }
}

extension ClipStore {
    static func available(_ row: Row) -> Bool {
        guard let value: String = row["file_availability"] else { return true }
        return value == FileAvailability.available.rawValue
    }

    func mutate(
        _ id: UUID, revision: UUID, now: Date, ifCurrent: @escaping @Sendable () -> Bool,
        change: @escaping @Sendable (Database, Row) throws -> Bool
    ) async throws -> Bool {
        try await writeIfCurrent(ifCurrent) { db in
            guard let row = try StoredContent.current(db, id: id, revision: revision, now: now, crypto: self.crypto),
                  try change(db, row) else { return false }
            try StoredPolicy.sign(db, id: id.uuidString, crypto: self.crypto)
            return true
        }
    }

    @discardableResult
    public func setFileAvailability(
        _ availability: FileAvailability, id: UUID, revision: UUID, now: Date = Date(),
        ifCurrent: @escaping @Sendable () -> Bool = { true }
    ) async throws -> Bool {
        try await mutate(id, revision: revision, now: now, ifCurrent: ifCurrent) { db, row in
            guard !HistoryOrder.protected(row), let previous: String = row["file_availability"],
                  previous != availability.rawValue else { return false }
            if availability == .available {
                guard let ref = try HistoryQuery.reference(db, row: row, crypto: self.crypto),
                      FileResolver().availability(of: ref) == .available else { return false }
            }
            try db.execute(sql: "UPDATE items SET file_availability = ? WHERE id = ?",
                           arguments: [availability.rawValue, id.uuidString])
            return true
        }
    }

    @discardableResult
    public func relinkProxy(
        id: UUID, revision: UUID, reference: FileReference, now: Date = Date(),
        ifCurrent: @escaping @Sendable () -> Bool = { true }
    ) async throws -> Bool {
        try await mutate(id, revision: revision, now: now, ifCurrent: ifCurrent) { db, row in
            guard !HistoryOrder.protected(row),
                  let previous = try HistoryQuery.reference(db, row: row, crypto: self.crypto),
                  previous.primaryType == reference.primaryType,
                  previous.fingerprint(using: self.crypto) == reference.fingerprint(using: self.crypto),
                  FileResolver().availability(of: reference) == .available else { return false }
            try StoredContent.update(db, id: id.uuidString, uti: PasteboardUTI.fileReference,
                                     bytes: reference.encoded(), crypto: self.crypto)
            try db.execute(sql: "UPDATE items SET file_availability = ? WHERE id = ?",
                           arguments: [FileAvailability.available.rawValue, id.uuidString])
            return true
        }
    }
}

extension ClipStore {
    /// Only confirmed, newly observed events use this path. Reconciliation never prunes.
    @discardableResult
    public func applyFileEvent(
        _ availability: FileAvailability, id: UUID, revision: UUID, policy: ProxyPolicy,
        now: Date = Date(), ifCurrent: @escaping @Sendable () -> Bool = { true }
    ) async throws -> Bool {
        guard availability == .inBin || availability == .deleted else {
            return try await setFileAvailability(availability, id: id, revision: revision, now: now, ifCurrent: ifCurrent)
        }
        return try await writeIfCurrent(ifCurrent) { db in
            guard let row = try StoredContent.current(db, id: id, revision: revision, now: now, crypto: self.crypto),
                  !HistoryOrder.protected(row), let value: String = row["file_availability"],
                  let previous = FileAvailability(rawValue: value),
                  previous != availability else { return false }
            if availability.shouldRemoveReference(after: previous, policy: policy, pinned: row["pinned"]) {
                _ = try self.deleteItems(ids: [id.uuidString], in: db)
            } else {
                try db.execute(sql: "UPDATE items SET file_availability = ? WHERE id = ?",
                               arguments: [availability.rawValue, id.uuidString])
                try StoredPolicy.sign(db, id: id.uuidString, crypto: self.crypto)
            }
            return true
        }
    }
}

extension ClipStore {
    /// The original bookmark may no longer resolve after the atomic rename.
    /// Keep a path comparison token in memory only for this confirmed edit.
    public struct ProxySavePlan: Sendable {
        fileprivate let id: UUID
        fileprivate let revision: UUID
        fileprivate let kind: StoredFile
        fileprivate let fingerprint: Data
        fileprivate let pathToken: Data
    }

    private func savePathToken(_ reference: FileReference, revision: UUID) -> Data? {
        guard reference.primaryType == .file, reference.revision.size <= 1_048_576 else { return nil }
        return try? FileResolver().withVerifiedURL(reference) { url in
            guard ["txt", "md", "markdown"].contains(url.pathExtension.lowercased()) else {
                throw FileAccessError.invalidReference
            }
            let canonical = url.resolvingSymlinksInPath().standardizedFileURL
            let domain = Data("CopyFrost.proxy-save.v1.\(revision.uuidString)\u{0}".utf8)
            return self.crypto.mac(domain + Data(canonical.path.utf8))
        }
    }

    public func planProxySave(
        id: UUID, revision: UUID, selectedURL: URL,
        now: @escaping @Sendable () -> Date = { Date() }, ifCurrent: @escaping @Sendable () -> Bool
    ) async throws -> ProxySavePlan? {
        guard !Task.isCancelled, ifCurrent(), selectedURL.isFileURL else { return nil }
        return try await dbQueue.read { db in
            guard !Task.isCancelled, ifCurrent(),
                  let row = try StoredContent.current(db, id: id, revision: revision, now: now(), crypto: self.crypto),
                  !HistoryOrder.protected(row), Self.available(row), (row["primary_type"] as String) == PrimaryType.file.rawValue,
                  let kind = try StoredFile.kind(db, row: row),
                  let original = try HistoryQuery.reference(db, row: row, crypto: self.crypto, kind: kind),
                  let token = self.savePathToken(original, revision: revision),
                  let selected = try? FileResolver().relink(original, to: selectedURL),
                  self.savePathToken(selected, revision: revision) == token,
                  !Task.isCancelled, ifCurrent() else { return nil }
            return ProxySavePlan(id: id, revision: revision, kind: kind,
                                 fingerprint: kind.fingerprint(original, crypto: self.crypto), pathToken: token)
        }
    }

    /// Accept only the verified result of the confirmed document save. A failed
    /// history update requires reconciliation, never another file write.
    @discardableResult
    public func commitProxySave(
        confirming plan: ProxySavePlan, replacement: FileReference,
        now: @escaping @Sendable () -> Date = { Date() }, ifCurrent: @escaping @Sendable () -> Bool
    ) async throws -> Bool {
        try await writeIfCurrent(ifCurrent) { db in
            guard let row = try StoredContent.current(db, id: plan.id, revision: plan.revision, now: now(), crypto: self.crypto),
                  !HistoryOrder.protected(row), Self.available(row), (row["primary_type"] as String) == PrimaryType.file.rawValue,
                  let previous = try HistoryQuery.reference(db, row: row, crypto: self.crypto, kind: plan.kind),
                  previous.primaryType == .file, plan.kind.fingerprint(previous, crypto: self.crypto) == plan.fingerprint,
                  previous.revision.volume == replacement.revision.volume,
                  self.savePathToken(replacement, revision: plan.revision) == plan.pathToken else { return false }
            if previous.revision == replacement.revision { return true }
            let fingerprint = plan.kind.fingerprint(replacement, crypto: self.crypto)
            guard previous.revision.inode != replacement.revision.inode,
                  try Int.fetchOne(db, sql: """
                    SELECT 1 FROM items WHERE id <> ? AND (content_hash = ? OR canonical_hash = ?) LIMIT 1
                    """, arguments: [plan.id.uuidString, fingerprint, fingerprint]) == nil else { return false }
            let bytes = try replacement.encoded()
            try StoredContent.update(db, id: plan.id.uuidString, uti: plan.kind.uti, bytes: bytes, crypto: self.crypto)
            try db.execute(sql: "UPDATE items SET content_hash = ?, canonical_hash = NULL, byte_size = ? WHERE id = ?",
                           arguments: [fingerprint, bytes.count, plan.id.uuidString])
            try StoredPolicy.sign(db, id: plan.id.uuidString, crypto: self.crypto)
            guard self.savePathToken(replacement, revision: plan.revision) == plan.pathToken,
                  (row["pinned"] as Bool) || ((row["expires_at"] as Double?) ?? .infinity) >= now().timeIntervalSince1970
            else { throw CancellationError() }
            return true
        }
    }
}
