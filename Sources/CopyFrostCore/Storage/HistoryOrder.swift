// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import GRDB

public enum SecretOrigin: String, Sendable, Hashable {
    case manual, automatic, legacy
}

/// A pin reserves an absolute slot even if deletion leaves a gap before it.
/// Rows captured since the last explicit move precede the manually ordered set.
struct HistoryOrder {
    struct Entry {
        let row: Row
        let slot: Int
        var id: String { row["id"] }
        var pinned: Bool { row["pinned"] }
    }

    let entries: [Entry]
    /// Records that fail their signature check. They hold no place in the order and are never written.
    let damaged: [DecryptFailureEvent]

    static func migrate(_ db: Database, crypto: CryptoBox) throws {
        let rows = try Row.fetchAll(db, sql: "SELECT * FROM items ORDER BY pinned DESC, last_seen_at DESC, id")
        for row in rows { try StoredPolicy.verify(row, crypto: crypto) }
        try db.alter(table: "items") { t in
            t.add(column: "revision", .text)
            t.add(column: "pin_slot", .integer)
            t.add(column: "manual_rank", .integer)
            t.add(column: "retention_seconds", .double)
            t.add(column: "retention_rule", .blob)
            t.add(column: "secret_origin", .text)
            t.add(column: "prior_type", .text)
            t.add(column: "file_availability", .text)
        }
        try db.execute(sql: "CREATE TABLE history_order (singleton INTEGER PRIMARY KEY CHECK(singleton = 1), manual INTEGER NOT NULL)")
        try db.execute(sql: "INSERT INTO history_order VALUES (1, 0)")
        for (index, row) in rows.enumerated() {
            let id: String = row["id"]
            let slot: Int? = (row["pinned"] as Bool) ? index : nil
            let origin: String? = protected(row) ? SecretOrigin.legacy.rawValue : nil
            try db.execute(sql: """
                UPDATE items SET pin_slot = ?, secret_origin = ?
                WHERE id = ?
                """, arguments: [slot, origin, id])
            try StoredPolicy.sign(db, id: id, crypto: crypto)
        }
    }

    static func protected(_ row: Row) -> Bool {
        HistoryQuery.shouldMaskPreview(primaryType: PrimaryType(rawValue: row["primary_type"]) ?? .other,
                                       redacted: row["redacted"], labels: HistoryQuery.decodeLabels(row["labels_json"]))
    }

    static func manual(_ db: Database) throws -> Bool {
        try Bool.fetchOne(db, sql: "SELECT manual FROM history_order WHERE singleton = 1") ?? false
    }

    init(_ db: Database, now: Date, crypto: CryptoBox, deliveryID: UUID? = nil, recentLimit: Int? = nil) throws {
        let sql = """
            SELECT items.*, EXISTS(
                SELECT 1 FROM payloads WHERE item_id = items.id AND uti = ?
                AND ciphertext IS NOT NULL AND length(ciphertext) > 0
            ) AS has_text, EXISTS(
                SELECT 1 FROM payloads WHERE item_id = items.id AND uti = ?
            ) AS has_file_url, EXISTS(
                SELECT 1 FROM payloads WHERE item_id = items.id AND uti = ?
            ) AS legacy_url FROM items
            """
        let ordinaryOrder = "manual_rank IS NOT NULL, manual_rank, last_seen_at DESC, id"
        var damaged: [DecryptFailureEvent] = []
        // SQL cannot tell a forged deadline, pin or rank, so a limit and the expiry count verified rows only.
        func live(_ condition: String, order: String, limit: Int = .max, id: UUID? = nil) throws -> [Row] {
            var args: [DatabaseValueConvertible] = [
                PasteboardUTI.utf8PlainText, PasteboardUTI.originalFile, PasteboardUTI.fileURL
            ]
            if let id { args.append(id.uuidString) }
            let cursor = try Row.fetchCursor(db, sql: sql + " WHERE " + condition + " ORDER BY " + order,
                                             arguments: StatementArguments(args))
            var rows: [Row] = []
            while rows.count < limit, let row = try cursor.next() {
                try Task.checkCancellation()
                guard try StoredPolicy.verified(row, crypto: crypto, damaged: &damaged) else { continue }
                let deadline: Double? = row["expires_at"]
                if (row["pinned"] as Bool) || deadline.map({ $0 >= now.timeIntervalSince1970 }) != false { rows.append(row.copy()) }
            }
            return rows
        }
        let rows: [Row]
        if let deliveryID {
            rows = try live("id = ?", order: "id", id: deliveryID)
        } else if let recentLimit {
            // The first K slots or grouped menu entries require at most K of each kind.
            // Avoid loading thousands of unrelated policy records for a small menu.
            rows = try live("pinned = 1", order: "pin_slot", limit: recentLimit)
                + live("pinned = 0", order: ordinaryOrder, limit: recentLimit)
        } else {
            rows = try live("1", order: ordinaryOrder)
        }
        self.damaged = damaged
        var reserved = Set<Int>()
        for row in rows {
            if row["pinned"] as Bool {
                guard let slot: Int = row["pin_slot"], slot >= 0, reserved.insert(slot).inserted else {
                    throw StoredPolicy.Failure.invalidMetadata
                }
            }
        }
        var next = 0
        entries = rows.map { row in
            if let slot: Int = row["pin_slot"] { return Entry(row: row, slot: slot) }
            while reserved.contains(next) { next += 1 }
            defer { next += 1 }
            return Entry(row: row, slot: next)
        }.sorted { $0.slot < $1.slot }
    }

    func persist(_ reordered: [Entry], in db: Database, crypto: CryptoBox) throws {
        for (index, entry) in reordered.enumerated() {
            try Task.checkCancellation()
            let slot: Int? = entry.pinned ? entries[index].slot : nil
            let previous: Int? = entry.row["manual_rank"]
            let reserved: Int? = entry.row["pin_slot"]
            if previous == index && reserved == slot { continue }
            try db.execute(sql: "UPDATE items SET manual_rank = ?, pin_slot = ? WHERE id = ?",
                           arguments: [index, slot, entry.id])
            try StoredPolicy.sign(db, id: entry.id, crypto: crypto)
        }
    }

    /// The former pin rejoins the ordinary rows at its current position. It may
    /// have received captures behind it while its slot was reserved.
    func releasePin(_ id: String, in db: Database, crypto: CryptoBox) throws {
        try persist(entries, in: db, crypto: crypto)
        try db.execute(sql: "UPDATE items SET pinned = 0, pin_slot = NULL WHERE id = ?", arguments: [id])
        try StoredPolicy.sign(db, id: id, crypto: crypto)
    }

    var display: [Entry] {
        // Legacy interleaving still determines the order within each group.
        entries.filter(\.pinned) + entries.filter { !$0.pinned }
    }
}

extension ClipStore {
    @discardableResult
    public func move(
        id: UUID, to: UUID, visibleIDs: [UUID], menu: Bool = false,
        now: Date = Date(), ifCurrent: @escaping @Sendable () -> Bool = { true }
    ) async throws -> Bool {
        try await writeIfCurrent(ifCurrent) { db in
            let order = try HistoryOrder(db, now: now, crypto: self.crypto)
            let visible = visibleIDs.map(\.uuidString)
            let ids = Set(visible)
            let display = order.display
            let projection = menu ? Array(display.prefix(visible.count)) : display.filter { ids.contains($0.id) }
            guard id != to, projection.map(\.id) == visible,
                  let source = projection.first(where: { $0.id == id.uuidString }),
                  let destination = projection.first(where: { $0.id == to.uuidString }),
                  source.pinned == destination.pinned else { return false }
            var moved = projection.filter { $0.pinned == source.pinned }
            guard let from = moved.firstIndex(where: { $0.id == source.id }),
                  let target = moved.firstIndex(where: { $0.id == destination.id }) else { return false }
            let positions = Set(moved.map(\.id))
            let dragged = moved.remove(at: from)
            moved.insert(dragged, at: target)
            var cursor = moved.makeIterator()
            // Write back into the original slots, including for a sparse filtered projection.
            let reordered = order.entries.map { positions.contains($0.id) ? (cursor.next() ?? $0) : $0 }
            try order.persist(reordered, in: db, crypto: self.crypto)
            return true
        }
    }

    @discardableResult
    public func recordSuccessfulPaste(
        id: UUID, revision: UUID, now: Date = Date(), ifCurrent: @escaping @Sendable () -> Bool = { true }
    ) async throws -> Bool {
        try await mutate(id, revision: revision, now: now, ifCurrent: ifCurrent) { db, row in
            guard !(row["pinned"] as Bool), Self.available(row) else { return false }
            let deadline: Date?
            if let rule: Data = row["retention_rule"] {
                deadline = try JSONDecoder().decode(TTLOption.self, from: rule).expiration(from: now)
            } else if let seconds: Double = row["retention_seconds"] {
                guard seconds > 0, seconds.isFinite else { return false }
                deadline = now.addingTimeInterval(seconds)
            } else {
                // Legacy users could shorten a deadline long after capture. Last seen
                // cannot tell us their chosen duration, so promote without renewing.
                deadline = (row["expires_at"] as Double?).map(Date.init(timeIntervalSince1970:))
            }
            if let deadline, deadline <= now { return false }
            // On the ordinary chronological path only the delivered row changes.
            // A tied or backwards clock still needs an explicit order.
            let ahead = try Int.fetchOne(db, sql: """
                SELECT 1 FROM items WHERE pinned = 0 AND manual_rank IS NULL AND id <> ?
                  AND last_seen_at >= ? AND \(HistoryQuery.notExpiredCondition) LIMIT 1
                """, arguments: [id.uuidString, now.timeIntervalSince1970, now.timeIntervalSince1970])
            if ahead == nil {
                try db.execute(sql: """
                    UPDATE items SET manual_rank = NULL, last_seen_at = MAX(last_seen_at, ?), expires_at = ? WHERE id = ?
                    """, arguments: [now.timeIntervalSince1970, deadline?.timeIntervalSince1970, id.uuidString])
                return true
            }
            let order = try HistoryOrder(db, now: now, crypto: self.crypto)
            var ordinary = order.entries.filter { !$0.pinned }
            guard let index = ordinary.firstIndex(where: { $0.id == id.uuidString }) else { return false }
            let used = ordinary.remove(at: index)
            ordinary.insert(used, at: 0)
            var cursor = ordinary.makeIterator()
            let promoted = order.entries.map { $0.pinned ? $0 : (cursor.next() ?? $0) }
            try order.persist(promoted, in: db, crypto: self.crypto)
            try db.execute(sql: """
                UPDATE items SET last_seen_at = MAX(last_seen_at, ?), expires_at = ? WHERE id = ?
                """, arguments: [now.timeIntervalSince1970, deadline?.timeIntervalSince1970, id.uuidString])
            return true
        }
    }
}

extension ClipStore {
    public struct UnpinPlan: Equatable, Sendable {
        fileprivate let id: UUID
        fileprivate let revision: String
        fileprivate let limit: Int
        fileprivate let victims: [String]
        fileprivate let versions: [String]
        public let includesProtected: Bool
        public var removalCount: Int { victims.count }
        public var removesFormerPin: Bool { victims.contains(id.uuidString) }
    }

    private func unpinPlan(_ db: Database, id: UUID, maxItems: Int, now: Date) throws -> UnpinPlan? {
        guard maxItems > 0 else { return nil }
        var damaged: [DecryptFailureEvent] = []
        // Every record is checked: a forged pin must not hide a damaged one from this query.
        let rows = try Row.fetchAll(db, sql: "SELECT * FROM items ORDER BY last_seen_at, id").filter { row in
            guard try StoredPolicy.verified(row, crypto: self.crypto, damaged: &damaged) else { return false }
            let live = (row["expires_at"] as Double?).map { $0 >= now.timeIntervalSince1970 } ?? true
            return (row["id"] as String) == id.uuidString || (!(row["pinned"] as Bool) && live)
        }
        guard let pin = rows.first(where: { ($0["id"] as String) == id.uuidString }),
              pin["pinned"] as Bool else { return nil }
        let deadline: Double? = pin["expires_at"]
        let expired = deadline.map { $0 < now.timeIntervalSince1970 } ?? false
        // Honor an earlier choice to keep an oversized history. One unpin costs at most one row.
        // The limit waits while a damaged record exists, as in enforceCapacity.
        let victims = expired ? [pin] : Array(rows.prefix(damaged.isEmpty && rows.count > maxItems ? 1 : 0))
        return UnpinPlan(id: id, revision: pin["revision"], limit: maxItems, victims: victims.map { $0["id"] },
                         versions: victims.map { $0["revision"] }, includesProtected: victims.contains(where: HistoryOrder.protected))
    }

    public func planUnpin(id: UUID, maxItems: Int, now: Date = Date()) async throws -> UnpinPlan? {
        try await dbQueue.read { db in try self.unpinPlan(db, id: id, maxItems: maxItems, now: now) }
    }

    public func unpin(
        confirming plan: UnpinPlan, now: Date = Date(), ifCurrent: @escaping @Sendable () -> Bool = { true }
    ) async throws -> [UUID] {
        try await writeIfCurrent(ifCurrent) { db in
            guard try self.unpinPlan(db, id: plan.id, maxItems: plan.limit, now: now) == plan
            else { throw ClearFailure.historyChanged }
            let removed = try self.deleteItems(ids: plan.victims, in: db)
            if !plan.removesFormerPin {
                let order = try HistoryOrder(db, now: now, crypto: self.crypto)
                try order.releasePin(plan.id.uuidString, in: db, crypto: self.crypto)
            }
            try db.execute(sql: "UPDATE history_order SET manual = 0")
            return removed
        }
    }
}

extension ClipStore {
    /// What a limit change would remove. Metadata only: no app, name or text, and no kind for a protected record.
    public struct CapacityPlan: Equatable, Sendable {
        public struct Victim: Identifiable, Equatable, Sendable {
            public let id: UUID
            public let capturedAt: Date
            /// nil for a protected record.
            public let type: PrimaryType?
            public var isProtected: Bool { type == nil }
        }

        public let limit: Int
        public let pinnedCount: Int
        /// In removal order, least recently seen first.
        public let victims: [Victim]
        fileprivate let ids: [String]
        fileprivate let revisions: [String]
        public var unpinnedCount: Int { ids.count }
        public var removalCount: Int { victims.count }
        public var protectedCount: Int { victims.count(where: \.isProtected) }
        public var includesProtected: Bool { victims.contains(where: \.isProtected) }
    }

    /// What a history limit counts against, and the pins it leaves alone.
    public struct CapacityCounts: Equatable, Sendable {
        public let unpinned: Int
        public let pinned: Int

        public init(unpinned: Int, pinned: Int) {
            self.unpinned = unpinned
            self.pinned = pinned
        }
    }

    /// For launch, before anything can capture or evict.
    public func unpinnedCount() throws -> Int {
        try dbQueue.read { try Int.fetchOne($0, sql: "SELECT COUNT(*) FROM items WHERE pinned = 0") ?? 0 }
    }

    public func capacityCounts() async throws -> CapacityCounts {
        try await dbQueue.read { db in
            let all = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM items") ?? 0
            let unpinned = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM items WHERE pinned = 0") ?? 0
            return CapacityCounts(unpinned: unpinned, pinned: all - unpinned)
        }
    }

    private func capacityPlan(_ db: Database, maxItems: Int) throws -> CapacityPlan {
        guard maxItems > 0 else { throw ClearFailure.historyChanged }
        let unpinned = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM items WHERE pinned = 0") ?? 0
        let excess = max(0, unpinned - maxItems)
        let rows = try Row.fetchCursor(db, sql: "SELECT * FROM items ORDER BY last_seen_at, id")
        var ids: [String] = []
        var revisions: [String] = []
        var victims: [CapacityPlan.Victim] = []
        var pinned = 0
        while let row = try rows.next() {
            try Task.checkCancellation()
            try StoredPolicy.verify(row, crypto: crypto)
            guard !(row["pinned"] as Bool) else { pinned += 1; continue }
            if ids.count < excess {
                guard let id = UUID(uuidString: row["id"]) else { throw StoredPolicy.Failure.invalidMetadata }
                let type = try Self.cleanupType(row)
                let protected = HistoryOrder.protected(row) || type == .credential || type == .personalInfo
                victims.append(.init(id: id, capturedAt: Date(timeIntervalSince1970: row["captured_at"]),
                                     type: protected ? nil : type))
            }
            ids.append(row["id"])
            revisions.append(row["revision"])
        }
        return CapacityPlan(limit: maxItems, pinnedCount: pinned, victims: victims, ids: ids, revisions: revisions)
    }

    /// The way out when damaged records made a limit fail with `error`, or nil when they are not the reason.
    public func damagedRecordRemedy(for error: Error) async -> String? {
        guard error as? StoredPolicy.Failure == .invalidMetadata else { return nil }
        let count = (try? await dbQueue.read { db -> Int in
            var damaged: [DecryptFailureEvent] = []
            let rows = try Row.fetchCursor(db, sql: "SELECT * FROM items")
            while let row = try rows.next() {
                _ = try StoredPolicy.verified(row, crypto: self.crypto, damaged: &damaged)
            }
            return damaged.count
        }) ?? 0
        guard count > 0 else { return nil }
        return count == 1
            ? String(localized: "One record can’t be read. Delete it from History or Clean Up History, then try again.")
            : String(localized: "\(count) records can’t be read. Delete them from History or Clean Up History, then try again.")
    }

    public func planCapacity(maxItems: Int) async throws -> CapacityPlan {
        try await dbQueue.read { try self.capacityPlan($0, maxItems: maxItems) }
    }

    public func enforceCapacity(
        confirming plan: CapacityPlan, ifCurrent: @escaping @Sendable () -> Bool = { true }
    ) async throws -> [UUID] {
        try await writeIfCurrent(ifCurrent) { db in
            guard try self.capacityPlan(db, maxItems: plan.limit) == plan else { throw ClearFailure.historyChanged }
            return try self.deleteItems(ids: Array(plan.ids.prefix(plan.removalCount)), in: db)
        }
    }
}
