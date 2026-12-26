// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import GRDB
@testable import CopyFrostCore

final class PolishHistoryTests: ClipStoreTestCase {
    private let now = Date(timeIntervalSince1970: 1_750_000_000)

    func testHistoryMoveUsesGroupedRowsAndKeepsOtherGroupSlots() async throws {
        let a = try await insertTextItem("alpha", capturedAt: now)
        let pin = try await insertTextItem("beta", capturedAt: now.addingTimeInterval(-1))
        let b = try await insertTextItem("gamma", capturedAt: now.addingTimeInterval(-2))
        try await store.setPinned(true, id: pin, now: now)
        let before = try await query.recent(now: now)
        XCTAssertEqual(before.map(\.id), [pin, a, b])
        XCTAssertEqual(before.map(\.quickNumber), [2, 1, 3])

        let moved = try await store.move(id: b, to: a, visibleIDs: before.map(\.id), now: now)
        XCTAssertTrue(moved)
        let after = try await query.recent(includePreviews: false, now: now)
        XCTAssertEqual(after.map(\.id), [pin, b, a])
        XCTAssertEqual(after.map(\.quickNumber), [2, 1, 3])
        XCTAssertTrue(after.allSatisfy { $0.preview.isEmpty })
        let stale = try await store.move(id: b, to: a, visibleIDs: before.map(\.id), now: now)
        XCTAssertFalse(stale)
    }

    func testFilteredAndLimitedCrossGroupDropsLeaveEverySlotAndRevisionAlone() async throws {
        var ids: [UUID] = []
        for index in 0..<5 {
            ids.append(try await insertTextItem("row \(index)", capturedAt: now.addingTimeInterval(-Double(index))))
        }
        try await store.setPinned(true, id: ids[4], now: now)
        let before = try await query.recent(now: now)
        let prefix = try await query.recent(limit: 3, now: now)
        XCTAssertEqual(prefix.map(\.quickNumber), [5, 1, 2])
        let moved = try await store.move(id: ids[4], to: ids[1], visibleIDs: prefix.map(\.id), menu: true, now: now)
        XCTAssertFalse(moved)
        let filtered = [ids[4], ids[1], ids[3]]
        let crossed = try await store.move(id: ids[3], to: ids[4], visibleIDs: filtered, now: now)
        XCTAssertFalse(crossed)
        let unchanged = try await query.recent(now: now)
        XCTAssertEqual(unchanged, before)
        let within = try await store.move(id: ids[3], to: ids[1], visibleIDs: filtered, now: now)
        XCTAssertTrue(within)
        let after = try await query.recent(now: now)
        XCTAssertEqual(after.map(\.id), [ids[4], ids[0], ids[3], ids[2], ids[1]])
        XCTAssertEqual(after.map(\.quickNumber), [5, 1, 2, 3, 4])
    }

    func testLegacyInterleavingPreservesRelativeOrderAndPinSlots() async throws {
        var ids: [UUID] = []
        for index in 0..<5 {
            ids.append(try await insertTextItem("row \(index)", capturedAt: now.addingTimeInterval(-Double(index))))
        }
        for index in [1, 3] { try await store.setPinned(true, id: ids[index], now: now) }
        let ordinary = [ids[0], ids[2], ids[4]]
        let moved = try await store.move(id: ids[4], to: ids[0], visibleIDs: ordinary, now: now)
        XCTAssertTrue(moved)
        try await store.dbQueue.write { db in try db.execute(sql: "UPDATE history_order SET manual = 1") }
        let grouped = try await query.recent(includePreviews: false, now: now)
        XCTAssertEqual(grouped.map(\.id), [ids[1], ids[3], ids[4], ids[0], ids[2]])
        XCTAssertEqual(grouped.map(\.quickNumber), [2, 4, 1, 3, 5])
        let pins = try await store.move(id: ids[3], to: ids[1], visibleIDs: grouped.map(\.id), now: now)
        XCTAssertTrue(pins)
        let after = try await query.recent(now: now)
        XCTAssertEqual(after.map(\.id), [ids[3], ids[1], ids[4], ids[0], ids[2]])
        XCTAssertEqual(after.map(\.quickNumber), [2, 4, 1, 3, 5])
    }
}
