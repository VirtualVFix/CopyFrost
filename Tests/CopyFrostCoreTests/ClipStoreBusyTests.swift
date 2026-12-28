// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import GRDB
@testable import CopyFrostCore

extension XCTestCase {
    /// Another connection takes the lock and lets go half a second later.
    func holdLock(on path: String, _ kind: Database.TransactionKind) throws {
        let other = try DatabaseQueue(path: path)
        let locked = DispatchSemaphore(value: 0)
        let released = DispatchGroup()
        DispatchQueue.global().async(group: released) {
            do {
                try other.writeWithoutTransaction { db in
                    try db.beginTransaction(kind)
                    locked.signal()
                    Thread.sleep(forTimeInterval: 0.5)
                    try db.commit()
                }
            } catch {
                XCTFail("The other connection: \(error)")
            }
        }
        addTeardownBlock { released.wait() }
        XCTAssertEqual(locked.wait(timeout: .now() + 5), .success, "The other connection holds the lock")
    }
}

/// The new copy of a restart can reach the history while the old one still writes to it.
final class ClipStoreBusyTests: ClipStoreTestCase {
    private var path = ""

    override func setUpWithError() throws {
        try super.setUpWithError()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        path = folder.appendingPathComponent("history.sqlite").path
        store = try ClipStore(databasePath: path, crypto: crypto)
        query = HistoryQuery(store: store)
    }

    func testASecondStoreWaitsForTheLockAndOpens() async throws {
        try await insertTextItem("A synthetic note about snowdrops")
        // Exclusive, as a writer is while it commits: it keeps readers out too.
        try holdLock(on: path, .exclusive)

        var second: ClipStore?
        XCTAssertNoThrow(second = try ClipStore(databasePath: path, crypto: crypto))
        XCTAssertEqual(try second?.unpinnedCount(), 1)
    }

    func testAnInsertWaitsForTheLock() async throws {
        try holdLock(on: path, .immediate)

        do {
            try await insertTextItem("A synthetic note about snowdrops")
        } catch {
            XCTFail("The insert gave up: \(error)")
        }
        XCTAssertEqual(try store.unpinnedCount(), 1)
    }
}
