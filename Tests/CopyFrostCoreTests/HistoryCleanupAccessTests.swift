// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import GRDB
import os
@testable import CopyFrostCore

@MainActor
final class HistoryCleanupAccessTests: XCTestCase {
    private actor Gate: AuthGating {
        private(set) var attempts = 0
        let allow: Bool
        let onPrompt: @MainActor @Sendable () -> Void

        init(allow: Bool = true, onPrompt: @escaping @MainActor @Sendable () -> Void = {}) {
            self.allow = allow
            self.onPrompt = onPrompt
        }

        func authenticate(reason: String) async -> Bool {
            attempts += 1
            await onPrompt()
            return allow
        }
    }

    func testRequirementFollowsTheActionAndSettings() {
        for onOpen in [false, true] {
            for forSecrets in [false, true] {
                var settings = AppSettings.default
                settings.requireTouchIDOnOpen = onOpen
                settings.requireTouchIDForCredentials = forSecrets
                XCTAssertEqual(HistoryCleanupAccess.open.requiresAuthentication(settings), onOpen)
                XCTAssertEqual(HistoryCleanupAccess.delete(includesProtected: false).requiresAuthentication(settings),
                               onOpen)
                XCTAssertEqual(HistoryCleanupAccess.delete(includesProtected: true).requiresAuthentication(settings),
                               onOpen || forSecrets)
            }
        }
    }

    func testProtectedRemovalRequiresFreshAuthEvenAfterOpen() async {
        var settings = AppSettings.default
        settings.requireTouchIDOnOpen = true
        settings.requireTouchIDForCredentials = true
        let gate = Gate()
        let opened = await HistoryCleanupAccess.open.authorize(settings: settings, gate: gate, ifCurrent: { true })
        let removed = await HistoryCleanupAccess.delete(includesProtected: true)
            .authorize(settings: settings, gate: gate, ifCurrent: { true })
        XCTAssertTrue(opened)
        XCTAssertTrue(removed)
        let attempts = await gate.attempts
        XCTAssertEqual(attempts, 2)
    }

    func testCredentialPolicyGatesOnlyProtectedDeletionWhenOpenIsUnrestricted() async {
        var settings = AppSettings.default
        settings.requireTouchIDOnOpen = false
        settings.requireTouchIDForCredentials = true
        let gate = Gate(allow: false)
        let opened = await HistoryCleanupAccess.open.authorize(settings: settings, gate: gate, ifCurrent: { true })
        let ordinary = await HistoryCleanupAccess.delete(includesProtected: false)
            .authorize(settings: settings, gate: gate, ifCurrent: { true })
        let protected = await HistoryCleanupAccess.delete(includesProtected: true)
            .authorize(settings: settings, gate: gate, ifCurrent: { true })
        XCTAssertTrue(opened)
        XCTAssertTrue(ordinary)
        XCTAssertFalse(protected)
        let attempts = await gate.attempts
        XCTAssertEqual(attempts, 1)
    }

    func testRevocationBeforeAndDuringPromptCannotAuthorizeDeletion() async {
        var settings = AppSettings.default
        settings.requireTouchIDOnOpen = true
        let visible = OSAllocatedUnfairLock(initialState: true)
        let gate = Gate { visible.withLock { $0 = false } }
        let action = HistoryCleanupAccess.delete(includesProtected: false)
        let denied = await action.authorize(settings: settings, gate: gate, ifCurrent: { false })
        let stale = await action.authorize(settings: settings, gate: gate, ifCurrent: { visible.withLock { $0 } })
        XCTAssertFalse(denied)
        XCTAssertFalse(stale)
        let attempts = await gate.attempts
        XCTAssertEqual(attempts, 1)
    }
}

final class HistoryStorageRecoveryTests: ClipStoreTestCase {
    func testLibraryChangeWaitsForCommittedCapacityReceiptBeforeApplying() async throws {
        for n in 1...8 { _ = try await insertTextItem("Example \(n)") }
        let plan = try await store.planCapacity(maxItems: 5)
        let lifetime = ContentLifetime()
        let current = lifetime.ticket()
        let changes = await GuideCapacityCommit()
        let store = try XCTUnwrap(self.store)
        let committed = AsyncStream<Void>.makeStream()
        let deliver = AsyncStream<Void>.makeStream()
        await changes.begin()
        let operation = Task {
            defer { committed.continuation.finish() }
            let ids = try await store.enforceCapacity(confirming: plan, ifCurrent: current)
            committed.continuation.yield(())
            for await _ in deliver.stream { break }
            return ids
        }
        // Simulate the actor servicing the library before receiving SQLite's success.
        for await _ in committed.stream { break }
        var config = TransformConfig.empty
        config.restoreTerminalOnCopy = true
        let pending = await changes.deferIfWriting(config)
        if !pending { lifetime.invalidate() }
        XCTAssertTrue(pending)
        var second = await changes.editingValue(.empty)
        second.disabledBuiltins.insert(BuiltinTransform.straightQuotes.id)
        let queued = await changes.deferIfWriting(second)
        XCTAssertTrue(queued)
        let editing = await changes.editingValue(.empty)
        XCTAssertTrue(editing.restoreTerminalOnCopy)
        XCTAssertTrue(editing.disabledBuiltins.contains(BuiltinTransform.straightQuotes.id))
        deliver.continuation.yield(())
        deliver.continuation.finish()
        let removed = try await operation.value
        XCTAssertEqual(removed.count, 3)
        XCTAssertTrue(current())
        let after = try await store.planCapacity(maxItems: 5)
        XCTAssertEqual(after.removalCount, 0)
        let staged = await changes.end()
        XCTAssertEqual(staged, second)
        XCTAssertTrue(staged?.restoreTerminalOnCopy == true)
        XCTAssertTrue(staged?.disabledBuiltins.contains(BuiltinTransform.straightQuotes.id) == true)
        let returned = await changes.editingValue(.empty)
        XCTAssertEqual(returned, .empty)
        let next = await changes.deferIfWriting(.empty)
        XCTAssertFalse(next)
    }

    func testGuideInvalidationBeforeAndInsideCapacityCommitLeavesHistoryIntact() async throws {
        for i in 1...8 { _ = try await insertTextItem("Example \(i)") }
        let plan = try await store.planCapacity(maxItems: 5)
        XCTAssertEqual(plan.removalCount, 3)
        let guide = ContentLifetime()
        for revokeOn in [1, 2, 3] {
            let current = guide.ticket()
            let calls = OSAllocatedUnfairLock(initialState: 0)
            do {
                _ = try await store.enforceCapacity(confirming: plan) {
                    let step = calls.withLock { n in n += 1; return n }
                    // Changing available transforms invalidates the same ticket while the
                    // confirmation is queued, working, or ready to commit the transaction.
                    if step == revokeOn { guide.invalidate() }
                    return current()
                }
                XCTFail("A superseded guide must not remove any records")
            } catch is CancellationError {}
            let remaining = try await store.planCapacity(maxItems: 5)
            XCTAssertEqual(remaining, plan)
            XCTAssertFalse(current())
        }
        let removed = try await store.enforceCapacity(confirming: plan, ifCurrent: guide.ticket())
        XCTAssertEqual(removed.count, 3)
    }

    func testProbeCommitsWithoutChangingHistoryRevisionsOrLogEntries() async throws {
        let id = try await insertTextItem("fixture", pinned: true)
        let before = try await query.deliveryRow(for: id)
        try await store.dbQueue.write { db in
            try db.execute(sql: """
                INSERT INTO app_log (id, timestamp, level, category, source, message)
                VALUES ('existing', 1, 'info', 'test', 'app', 'fixture')
                """)
        }
        let observer = HistoryRevision(queue: store.dbQueue)
        let generation = observer.current
        try await store.probeHistoryStorage()
        let after = try await query.deliveryRow(for: id)
        XCTAssertNotNil(before?.revision)
        XCTAssertEqual(before?.revision, after?.revision)
        XCTAssertEqual(observer.current, generation)
        let ids = try await store.dbQueue.read { db in try String.fetchAll(db, sql: "SELECT id FROM app_log") }
        XCTAssertEqual(ids, ["existing"])
    }

    func testDatabasePageLimitRefusesRecoveryUntilCapacityIsAvailable() async throws {
        try await store.dbQueue.write { db in
            let free = try Int.fetchOne(db, sql: "PRAGMA freelist_count") ?? 0
            let size = try Int.fetchOne(db, sql: "PRAGMA page_size") ?? 4096
            if free > 0 {
                try db.execute(sql: "CREATE TABLE filler (bytes BLOB)")
                try db.execute(sql: "INSERT INTO filler VALUES (zeroblob(?))", arguments: [free * size])
            }
            let pages = try XCTUnwrap(Int.fetchOne(db, sql: "PRAGMA page_count"))
            let maximum = try Int.fetchOne(db, sql: "PRAGMA max_page_count = \(pages)")
            XCTAssertEqual(maximum, pages)
        }
        do {
            try await store.probeHistoryStorage()
            XCTFail("An unchanged item count cannot demonstrate available storage")
        } catch {
            XCTAssertTrue(HistoryStorageFailure.isFull(error))
        }
        try await store.dbQueue.write { db in
            _ = try Int.fetchOne(db, sql: "PRAGMA max_page_count = 100000")
        }
        try await store.probeHistoryStorage()
        let count = try await store.dbQueue.read { db in try Int.fetchOne(db, sql: "SELECT count(*) FROM app_log") }
        XCTAssertEqual(count, 0)
    }

    func testFailureAfterAllocationRollsBackTheProbe() async throws {
        try await store.dbQueue.write { db in
            try db.execute(sql: """
                CREATE TRIGGER reject_probe BEFORE DELETE ON app_log
                BEGIN SELECT RAISE(ABORT, 'fixture'); END
                """)
        }
        do {
            try await store.probeHistoryStorage()
            XCTFail("A failed cleanup of the probe must prevent recovery")
        } catch {
            XCTAssertFalse(HistoryStorageFailure.isFull(error))
        }
        let count = try await store.dbQueue.read { db in try Int.fetchOne(db, sql: "SELECT count(*) FROM app_log") }
        XCTAssertEqual(count, 0)
    }
}
