// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import GRDB

public enum HistoryOpening {
    public enum Failure: Error {
        case missingKey
        case incompleteStore
    }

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
        var config = Configuration()
        config.readonly = true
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
