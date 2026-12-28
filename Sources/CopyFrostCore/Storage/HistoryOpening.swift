// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import GRDB
import SQLite3

public enum HistoryOpening {
    public enum Failure: Error {
        case missingKey
        case incompleteStore
    }

    /// After a restart the old copy can still finish a write. SQLite would fail at once.
    static let wait: TimeInterval = 2

    /// Check read-only before Keychain creation or schema migrations can change either side.
    public static func requiresExistingKey(at url: URL) throws -> Bool {
        do {
            _ = try url.resourceValues(forKeys: [.fileSizeKey])
        } catch CocoaError.fileReadNoSuchFile {
            if FileManager.default.fileExists(atPath: url.path + "-wal") {
                throw Failure.incompleteStore
            }
            return false
        }
        do {
            return try holdsRecords(at: url)
        } catch let error as DatabaseError where error.extendedResultCode == .SQLITE_READONLY_ROLLBACK {
            // An interrupted write left a journal, and a read-only connection cannot roll it back.
            try rollBack(at: url)
            return try holdsRecords(at: url)
        }
    }

    /// SQLite rolls back at the first read. GRDB's writable open would also create a missing file,
    /// which the next check would take for an empty history.
    private static func rollBack(at url: URL) throws {
        var connection: OpaquePointer?
        defer { sqlite3_close(connection) }
        var code = sqlite3_open_v2(url.path, &connection, SQLITE_OPEN_READWRITE, nil)
        if code == SQLITE_OK {
            sqlite3_busy_timeout(connection, Int32(wait * 1000))
            code = sqlite3_exec(connection, "SELECT 1 FROM sqlite_master LIMIT 1", nil, nil, nil)
        }
        guard code == SQLITE_OK else { throw DatabaseError(resultCode: ResultCode(rawValue: code)) }
    }

    private static func holdsRecords(at url: URL) throws -> Bool {
        var config = Configuration()
        config.readonly = true
        config.busyMode = .timeout(wait)
        let dbQueue = try DatabaseQueue(path: url.path, configuration: config)
        return try dbQueue.read { db in
            guard try db.tableExists("items") else {
                if try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM sqlite_master WHERE type = 'table'") == 0 {
                    return false
                }
                throw Failure.incompleteStore
            }
            return try Bool.fetchOne(db, sql: "SELECT EXISTS(SELECT 1 FROM items)") == true
        }
    }
}
