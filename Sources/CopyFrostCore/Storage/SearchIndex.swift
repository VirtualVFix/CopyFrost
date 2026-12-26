// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import GRDB
import os

/// One row of the in-memory search index: the item id and its normalized,
/// already-gated plain text. Built only for rows the mask and expiry gates
/// passed; in memory only, never persisted, never logged.
public struct SearchIndexEntry: Equatable, Sendable {
    public let id: UUID
    public let text: String
    public init(id: UUID, text: String) { self.id = id; self.text = text }
}

/// The seam between the index and its two clients: the capture path (writes) and
/// the panel view model (reads). Methods never throw: an index problem degrades
/// search, it must never fail a capture or a keystroke.
public protocol SearchIndexing: Sendable {
    func add(id: UUID, text: String) async
    func remove(ids: [UUID]) async
    /// nil requests a scan. For patterns these are candidates only. HistoryQuery
    /// checks the complete field, including content beyond the indexed prefix.
    func matchingIDs(for needle: String) async -> Set<UUID>?
}

public extension SearchIndexing {
    /// Replaces the entry of an item whose change is already committed. Cancelling the caller must not
    /// stop this halfway: between the two steps the item is in no search, and a cancelled write wipes the index.
    func update(_ id: UUID, from query: HistoryQuery, ifCurrent: @escaping @MainActor () -> Bool) async {
        await Task {
            await remove(ids: [id])
            guard await ifCurrent(), let entry = try? await query.indexableEntry(for: id),
                  await ifCurrent() else { return }
            await add(id: id, text: entry.text)
        }.value
    }
}

public actor SearchIndex: SearchIndexing {
    private static let log = Logger(subsystem: "ai.copyfrost.CopyFrost", category: "search")
    /// Per-row cap on indexed characters. Text payloads can be 4 MiB
    /// (maxInlineTextBytes); indexing megabytes per row buys nothing a user would
    /// type a search for and multiplies the in-memory trigram size. 16K characters
    /// covers any clip someone realistically searches by content.
    static let indexedTextBudget = 16_384

    /// nil = unavailable (never built, wiped by lock, or degraded after an error).
    /// Non-nil = the live in-memory database holding the one FTS5 table.
    private var dbQueue: DatabaseQueue?

    private enum Mutation {
        case upsert(String)
        case remove
    }

    private let query: HistoryQuery?
    private var generation = UUID()
    private var pending: [UUID: Mutation]?
    private var validating: [UUID: UUID] = [:]

    public init(query: HistoryQuery? = nil) {
        self.query = query
    }

    private static func makeQueue() throws -> DatabaseQueue {
        var config = Configuration()
        config.prepareDatabase { db in
            // The index must never touch disk. The queue itself is in-memory (no
            // path), and temp_store=MEMORY keeps FTS merge/sort scratch off /tmp.
            try db.execute(sql: "PRAGMA temp_store = MEMORY")
        }
        let queue = try DatabaseQueue(configuration: config) // in-memory database
        try queue.write { db in
            try db.create(virtualTable: "clip_fts", using: FTS5()) { t in
                // trigram: true substring matching, case-insensitive by default.
                // unicode61(+prefix) was rejected: token-prefix only, no infix match,
                // which fails the "substring" half of the design intent.
                t.tokenizer = FTS5TokenizerDescriptor(components: ["trigram"])
                t.column("text")
                t.column("coverage")
                t.column("id").notIndexed()
            }
        }
        return queue
    }

    /// Keep the snapshot private until every mutation that arrived during a suspension is applied.
    public func rebuildIfNeeded(entries: @Sendable () async throws -> [SearchIndexEntry]) async {
        guard dbQueue == nil, pending == nil else { return }
        let current = generation
        pending = [:]
        do {
            let batch = try await entries()
            guard current == generation else { return }
            let queue = try Self.makeQueue()
            try await queue.write { db in
                // The queue is empty. Avoid scanning every preceding FTS row for each insert.
                var seen: Set<UUID> = []
                for entry in batch.reversed() where seen.insert(entry.id).inserted {
                    try Self.insert(db, id: entry.id, text: entry.text)
                }
            }
            while current == generation, let changes = pending {
                if changes.isEmpty {
                    pending = nil
                    dbQueue = queue
                    return
                }
                pending = [:]
                try await queue.write { db in
                    for (id, change) in changes {
                        switch change {
                        case .upsert(let text): try Self.upsert(db, id: id, text: text)
                        case .remove: try Self.delete(db, id: id)
                        }
                    }
                }
            }
        } catch {
            if current == generation { degrade(error) }
        }
    }

    public func add(id: UUID, text: String) async {
        guard dbQueue != nil || pending != nil else { return }
        let current = generation
        do {
            let committed: String
            if let query {
                let token = UUID()
                validating[id] = token
                let entry = try await query.indexableEntry(for: id)
                guard validating[id] == token else { return }
                validating[id] = nil
                guard let entry else {
                    await remove(ids: [id])
                    return
                }
                committed = entry.text
            } else {
                committed = text
            }
            guard let dbQueue else {
                pending?[id] = .upsert(committed)
                return
            }
            try await dbQueue.write { db in try Self.upsert(db, id: id, text: committed) }
        } catch {
            if current == generation { degrade(error) }
        }
    }

    public func remove(ids: [UUID]) async {
        guard !ids.isEmpty else { return }
        for id in ids {
            validating[id] = nil
            pending?[id] = .remove
        }
        guard let dbQueue else { return }
        let current = generation
        do {
            try await dbQueue.write { db in
                for start in stride(from: 0, to: ids.count, by: 500) {
                    let batch = ids[start..<min(start + 500, ids.count)].map(\.uuidString)
                    let placeholders = batch.map { _ in "?" }.joined(separator: ",")
                    try db.execute(sql: "DELETE FROM clip_fts WHERE id IN (\(placeholders))",
                                   arguments: StatementArguments(batch))
                }
            }
        } catch {
            if current == generation { degrade(error) }
        }
    }

    public func matchingIDs(for needle: String) async -> Set<UUID>? {
        guard let dbQueue else { return nil }
        let pattern: String
        if HistoryTextMatch.isPattern(needle) {
            guard let term = HistoryTextMatch(needle)?.indexTerm else { return nil }
            // A missing trigram cannot rule out a match beyond the indexed prefix.
            pattern = "text : \(Self.quoted(term)) OR coverage : partial"
        } else {
            guard let terms = Self.matchPattern(for: needle) else { return nil }
            pattern = "text : (\(terms))"
        }
        let current = generation
        do {
            let ids = try await dbQueue.read { db in
                try String.fetchAll(db, sql: "SELECT id FROM clip_fts WHERE clip_fts MATCH ?", arguments: [pattern])
            }
            guard current == generation else { return nil }
            var matches = Set(ids.compactMap(UUID.init(uuidString:)))
            if let query, !matches.isEmpty {
                matches = try await query.eligibleIndexIDs(matches)
            }
            return current == generation ? matches : nil
        } catch is CancellationError {
            return nil
        } catch {
            if current == generation { degrade(error) }
            return nil
        }
    }

    /// Lock / panic: drop the whole in-memory database. Releasing the queue closes
    /// the connection and frees its pages; nothing was ever on disk. Rebuild happens
    /// via rebuildIfNeeded on the next panel open (feature-05 will move that behind
    /// its auth gate).
    public func wipe() {
        generation = UUID()
        pending = nil
        validating.removeAll()
        dbQueue = nil
    }

    /// Any index error drops to unavailable rather than running half an index:
    /// under "narrows, never adds", a silently missing entry is an invisible
    /// content-search miss, while unavailable falls back to today's behavior.
    /// Error TYPE only, never content, never the needle (project rules §6: the needle
    /// is user input and could itself be a secret being typed).
    private func degrade(_ error: Error) {
        Self.log.error("search index degraded: \(String(describing: type(of: error)), privacy: .public)")
        wipe()
    }

    private static func delete(_ db: Database, id: UUID) throws {
        try db.execute(sql: "DELETE FROM clip_fts WHERE id = ?", arguments: [id.uuidString])
    }

    /// Delete-then-insert so re-adding an id is idempotent. The DELETE is a linear
    /// scan over the UNINDEXED column; fine for a few thousand in-memory rows. A
    /// rowid map is the upgrade if profiling ever cares.
    private static func upsert(_ db: Database, id: UUID, text: String) throws {
        try delete(db, id: id)
        try insert(db, id: id, text: text)
    }

    private static func insert(_ db: Database, id: UUID, text: String) throws {
        let partial = text.count >= indexedTextBudget || text.utf8.contains(0)
        try db.execute(sql: "INSERT INTO clip_fts (text, coverage, id) VALUES (?, ?, ?)",
                       arguments: [text.lowercased().precomposedStringWithCanonicalMapping,
                                   partial ? "partial" : "", id.uuidString])
    }

    private static func quoted(_ term: String) -> String {
        let normalized = term.lowercased().precomposedStringWithCanonicalMapping
        return "\"" + normalized.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// Builds the FTS5 MATCH pattern, or nil when the needle cannot use the trigram
    /// index. The rule: EVERY whitespace-separated term must be >= 3 characters
    /// (trigram matches nothing shorter, and one dead term would AND the whole
    /// query to zero). Each term becomes a quoted string (internal quotes doubled,
    /// so user input can never inject FTS5 syntax), joined with AND: every term
    /// must appear as a substring, anywhere, any order.
    static func matchPattern(for needle: String) -> String? {
        let terms = needle.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !terms.isEmpty, terms.allSatisfy({ $0.count >= 3 }) else { return nil }
        return terms.map(quoted).joined(separator: " AND ")
    }

    /// What the index stores for a row: the same single-line whitespace collapse the
    /// preview uses (so any preview substring is also an index substring), capped at
    /// the budget. nil for content that collapses to nothing (whitespace-only).
    public static func normalizedEntryText(_ text: String) -> String? {
        let collapsed = HistoryQuery.collapseToSingleLine(text)
        guard !collapsed.isEmpty else { return nil }
        return String(collapsed.prefix(indexedTextBudget))
    }
}
