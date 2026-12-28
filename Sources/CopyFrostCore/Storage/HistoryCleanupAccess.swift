// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import GRDB

public enum HistoryCleanupAccess: Sendable {
    case open
    case delete(includesProtected: Bool)

    public func requiresAuthentication(_ settings: AppSettings) -> Bool {
        switch self {
        case .open: settings.requireTouchIDOnOpen
        case .delete(let protected):
            settings.requireTouchIDOnOpen || (protected && settings.requireTouchIDForCredentials)
        }
    }

    /// A successful challenge is scoped to this request and the still-visible window.
    @MainActor
    public func authorize(settings: AppSettings, gate: any AuthGating,
                          ifCurrent: @MainActor () -> Bool) async -> Bool {
        guard !Task.isCancelled, ifCurrent() else { return false }
        guard requiresAuthentication(settings) else { return true }
        let reason = switch self {
        case .open: String(localized: "review clipboard history for cleanup")
        case .delete(true): String(localized: "delete selected protected items from History")
        case .delete(false): String(localized: "delete selected items from History")
        }
        guard await gate.authenticate(reason: reason) else { return false }
        return !Task.isCancelled && ifCurrent()
    }
}

extension ClipStore {
    /// Exercise a page allocation and commit in the actual History database. The synthetic
    /// row disappears in the same transaction, without touching items or their revisions.
    public func probeHistoryStorage() async throws {
        try Task.checkCancellation()
        try await dbQueue.write { db in
            try Task.checkCancellation()
            let id = UUID().uuidString
            guard let pageSize = try Int.fetchOne(db, sql: "PRAGMA page_size"),
                  (512...65536).contains(pageSize) else { throw ProbeFailure.unavailable }
            try db.execute(sql: """
                INSERT INTO app_log (id, timestamp, level, category, source, message)
                VALUES (?, 0, 'info', 'maintenance', 'app', zeroblob(?))
                """, arguments: [id, pageSize])
            guard db.changesCount == 1 else { throw ProbeFailure.unavailable }
            try db.execute(sql: "DELETE FROM app_log WHERE id = ?", arguments: [id])
            guard db.changesCount == 1 else { throw ProbeFailure.unavailable }
            try Task.checkCancellation()
        }
    }

    private enum ProbeFailure: Error { case unavailable }
}
