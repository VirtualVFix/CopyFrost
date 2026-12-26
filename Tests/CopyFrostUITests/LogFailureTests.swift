// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && COPYFROST_LOGS
import CryptoKit
import GRDB
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class LogFailureTests: XCTestCase {
    private func fixture() async throws -> (DatabaseQueue, LogsViewModel) {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let log = LogStore(dbQueue: store.dbQueue, policy: .debug)
        await log.append(LogEntry(timestamp: Date(), level: .info, category: "test",
                                  source: .app, message: "Synthetic activity"))
        let vm = LogsViewModel(store: log, policy: .debug)
        vm.load()
        await vm.loadTask?.value
        XCTAssertEqual(vm.entries.count, 1)
        return (store.dbQueue, vm)
    }

    func testReadFailureKeepsLastTimelineUntilRetry() async throws {
        let (db, vm) = try await fixture()
        let prior = vm.timeline
        try await db.write { try $0.execute(sql: "ALTER TABLE app_log RENAME TO offline_log") }
        vm.load()
        await vm.loadTask?.value
        XCTAssertEqual(vm.timeline, prior)
        XCTAssertTrue(vm.loadFailed)
        XCTAssertFalse(vm.clearFailed)
        XCTAssertFalse(vm.isLoading)

        try await db.write { try $0.execute(sql: "ALTER TABLE offline_log RENAME TO app_log") }
        vm.load()
        await vm.loadTask?.value
        XCTAssertEqual(vm.timeline, prior)
        XCTAssertFalse(vm.loadFailed)
    }

    func testFailedClearAndFailedReadPreserveLastTimeline() async throws {
        let (db, vm) = try await fixture()
        let prior = vm.timeline
        try await db.write { try $0.execute(sql: "ALTER TABLE app_log RENAME TO offline_log") }
        vm.clear()
        await vm.loadTask?.value
        XCTAssertTrue(vm.clearFailed)
        XCTAssertTrue(vm.loadFailed)
        XCTAssertEqual(vm.timeline, prior)
        XCTAssertFalse(vm.isLoading)
    }

    func testRejectedDeleteReportsFailureAndAllowsConfirmedRetry() async throws {
        let (db, vm) = try await fixture()
        try await db.write { db in
            try db.execute(sql: """
                CREATE TRIGGER reject_clear BEFORE DELETE ON app_log
                BEGIN SELECT RAISE(ABORT, 'synthetic failure'); END
                """)
        }
        vm.clear()
        await vm.loadTask?.value
        XCTAssertTrue(vm.clearFailed)
        XCTAssertFalse(vm.loadFailed)
        XCTAssertEqual(vm.entries.count, 1)

        try await db.write { try $0.execute(sql: "DROP TRIGGER reject_clear") }
        vm.clear()
        await vm.loadTask?.value
        XCTAssertFalse(vm.clearFailed)
        XCTAssertTrue(vm.entries.isEmpty)
    }

    func testReadFailureAfterCommittedClearDoesNotRestoreDeletedEntries() async throws {
        let (db, vm) = try await fixture()
        try await db.write { try $0.execute(sql: "ALTER TABLE app_log RENAME COLUMN message TO offline_message") }
        vm.clear()
        await vm.loadTask?.value
        XCTAssertFalse(vm.clearFailed)
        XCTAssertTrue(vm.loadFailed)
        XCTAssertTrue(vm.entries.isEmpty)

        try await db.write { try $0.execute(sql: "ALTER TABLE app_log RENAME COLUMN offline_message TO message") }
        vm.load()
        await vm.loadTask?.value
        XCTAssertFalse(vm.loadFailed)
        XCTAssertTrue(vm.entries.isEmpty)
    }

    func testMissingTableIsNotAnEmptyLogOrSuccessfulClear() async throws {
        let db = try DatabaseQueue()
        let log: any LogReading = LogStore(dbQueue: db, policy: .debug)
        do {
            _ = try await log.readRecent(limit: 10, source: nil, minLevel: nil)
            XCTFail("Missing log table returned a successful read")
        } catch {
            XCTAssertEqual(error as? LogStoreError, .read)
        }
        do {
            try await log.clearAll()
            XCTFail("Missing log table returned a successful clear")
        } catch {
            XCTAssertEqual(error as? LogStoreError, .clear)
        }

        let vm = LogsViewModel(store: log)
        vm.load()
        await vm.loadTask?.value
        XCTAssertTrue(vm.loadFailed)
        XCTAssertFalse(vm.clearFailed)
        XCTAssertFalse(vm.isLoading)
    }
}
#endif
