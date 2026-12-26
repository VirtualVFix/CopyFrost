// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import GRDB
@testable import CopyFrostCore

/// GRDB's subscript traps on a value of another type, so one damaged activity row would stop the app
/// when Logs opens. Such a row is left out and the rest of the log keeps working.
final class DamagedLogRowTests: ClipStoreTestCase {
    private let base = Date(timeIntervalSince1970: 1_700_000_000)
    private let policy = LogRetentionPolicy(maxEntries: 2, maxAge: 30 * 86_400, minLevel: .debug)

    private static let text = ["x'FF'", "CAST(%@ AS BLOB)"]
    private static let columns: [(name: String, values: [String])] = [
        ("id", ["NULL", "'text'"] + text), ("timestamp", ["NULL", "'text'", "x'FF'"]),
        ("level", ["NULL", "'loud'"] + text), ("category", ["NULL"] + text),
        ("source", ["NULL", "'elsewhere'"] + text), ("kind", text), ("action", text),
        ("notice_id", text), ("message", ["NULL"] + text)
    ]

    private func entry(_ message: String, at offset: TimeInterval) -> LogEntry {
        LogEntry(timestamp: base.addingTimeInterval(offset), level: .warning, category: "notice", source: .notice,
                 kind: .watchedFolderAccessLost, action: .grantFolderAccess, noticeID: "synthetic-notice",
                 message: message)
    }

    /// The rebuilt table accepts a NULL everywhere, as a damaged file would.
    private func acceptAnyValue() async throws {
        try await store.dbQueue.write { db in
            let table = try XCTUnwrap(String.fetchOne(
                db, sql: "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'app_log'"))
            let loose = table.replacingOccurrences(of: " NOT NULL", with: "")
                .replacingOccurrences(of: "CREATE TABLE \"app_log\"", with: "CREATE TABLE \"loose\"")
            XCTAssertTrue(loose.hasPrefix("CREATE TABLE \"loose\""))
            try db.execute(sql: loose)
            try db.execute(sql: "INSERT INTO loose SELECT * FROM app_log")
            try db.execute(sql: "DROP TABLE app_log")
            try db.execute(sql: "ALTER TABLE loose RENAME TO app_log")
        }
    }

    private func damage(_ message: String, column: String, value: String) async throws {
        let sql = "UPDATE app_log SET \(column) = \(String(format: value, column)) WHERE message = ?"
        try await store.dbQueue.write { db in
            try db.execute(sql: sql, arguments: [message])
            XCTAssertEqual(db.changesCount, 1)
        }
    }

    private func storedMessages() async throws -> [String] {
        try await store.dbQueue.read { db in
            try String.fetchAll(db, sql: "SELECT message FROM app_log ORDER BY message")
        }
    }

    private func exported(_ log: LogStore) async throws -> [String] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try await decoder.decode([LogEntry].self, from: log.export()).map(\.message)
    }

    func testDamagedColumnLeavesOnlyThatRowOut() async throws {
        let log = LogStore(dbQueue: store.dbQueue, policy: policy)
        try await acceptAnyValue()
        for column in Self.columns {
            for value in column.values {
                let label = "\(column.name) = \(value)"
                try await log.clearAll()
                await log.append(entry("good", at: 0))
                let good = try await log.readRecent()
                await log.append(entry("damaged", at: 1))
                try await damage("damaged", column: column.name, value: value)

                let listed = try await log.readRecent()
                XCTAssertEqual(listed, good, label)
                let filtered = try await log.readRecent(source: .notice, minLevel: .info)
                XCTAssertEqual(filtered, good, label)
                let file = try await exported(log)
                XCTAssertEqual(file, ["good"], label)
                await log.purge(now: base.addingTimeInterval(10))
                let afterPurge = try await log.readRecent()
                XCTAssertEqual(afterPurge, good, label)
            }
        }
    }

    func testDamagedTimestampDoesNotTakeAValidRowsPlace() async throws {
        let log = LogStore(dbQueue: store.dbQueue, policy: policy)
        try await acceptAnyValue()
        for value in ["NULL", "'text'", "x'FF'"] {
            try await log.clearAll()
            await log.append(entry("first", at: 0))
            await log.append(entry("second", at: 1))
            await log.append(entry("damaged", at: 2))
            try await damage("damaged", column: "timestamp", value: value)

            await log.purge(now: base.addingTimeInterval(10))
            let left = try await storedMessages()
            XCTAssertEqual(left, ["first", "second"], value)
            let listed = try await log.readRecent(limit: 2)
            XCTAssertEqual(listed.map(\.message), ["second", "first"], value)
        }
    }

    // A NULL in `id NOT IN (...)` matches nothing, which would stop the trim for every row.
    func testPurgeStillTrimsWhenARowHasNoID() async throws {
        let log = LogStore(dbQueue: store.dbQueue, policy: policy)
        await log.append(entry("aged", at: -40 * 86_400))
        await log.append(entry("first", at: 0))
        await log.append(entry("damaged", at: 1))
        await log.append(entry("second", at: 2))
        try await damage("damaged", column: "id", value: "NULL")

        await log.purge(now: base.addingTimeInterval(10))

        let left = try await storedMessages()
        XCTAssertEqual(left, ["damaged", "second"])
    }

    func testUnchangedRowsReadAsWritten() async throws {
        let log = LogStore(dbQueue: store.dbQueue, policy: .debug)
        let full = entry("every field", at: 3.25)
        let bare = LogEntry(timestamp: base, level: .debug, category: "capture", source: .app, message: "no optionals")
        let epoch = LogEntry(timestamp: Date(timeIntervalSince1970: 0), level: .error, category: "maintenance",
                             source: .app, message: "epoch")
        for written in [full, bare, epoch] { await log.append(written) }
        let integerID = UUID()
        try await store.dbQueue.write { db in
            try db.execute(sql: """
                INSERT INTO app_log (id, timestamp, level, category, source, message)
                VALUES (?, 1700000001, 'info', 'settings', 'app', 'integer literal')
                """, arguments: [integerID.uuidString])
        }
        let types = try await store.dbQueue.read { db in
            try String.fetchAll(db, sql: "SELECT DISTINCT typeof(timestamp) FROM app_log")
        }
        XCTAssertEqual(types, ["real"])

        let listed = try await log.readRecent()

        let integer = LogEntry(id: integerID, timestamp: base.addingTimeInterval(1), level: .info,
                               category: "settings", source: .app, message: "integer literal")
        XCTAssertEqual(listed, [numbered(full, 1), numbered(integer, 4), numbered(bare, 2), numbered(epoch, 3)])
    }

    private func numbered(_ entry: LogEntry, _ rowid: Int64) -> LogEntry {
        LogEntry(id: entry.id, timestamp: entry.timestamp, level: entry.level, category: entry.category,
                 source: entry.source, kind: entry.kind, action: entry.action, noticeID: entry.noticeID,
                 message: entry.message, rowid: rowid)
    }
}
