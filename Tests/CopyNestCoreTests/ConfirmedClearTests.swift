// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyNestCore

final class ConfirmedClearTests: ClipStoreTestCase {
    func testIndividualMutationsRollBackIfLockRevokesCommitPermission() async throws {
        let id = try await insertTextItem("unchanged")
        let initial = try await query.deliveryRow(for: id)
        for allowed in [0, 1, 2] {
            for action in 0..<4 {
                let current = Self.validForChecks(allowed)
                do {
                    switch action {
                    case 0: try await store.setPinned(true, id: id, ifCurrent: current)
                    case 1: try await store.setExpiry(.distantFuture, id: id, ifCurrent: current)
                    case 2: _ = try await store.reclassifyAsCredential(id: id, ifCurrent: current)
                    default: try await store.delete(id: id, ifCurrent: current)
                    }
                    XCTFail("A revoked mutation must throw")
                } catch is CancellationError {}
                let row = try await query.deliveryRow(for: id)
                XCTAssertEqual(row, initial)
            }
        }
    }

    func testPlanAloneChangesNothingAndOnlyUnpinnedAreRemoved() async throws {
        let pinned = try await insertTextItem("pinned sample", pinned: true)
        let ordinary = try await insertTextItem("ordinary")
        let protected = try await insertTextItem("synthetic protected", primaryType: .credential)
        let plan = try await store.planUnpinnedClear()
        XCTAssertEqual(plan.count, 2)
        XCTAssertTrue(plan.includesProtected)
        let before = try await query.count()
        XCTAssertEqual(before, 3)
        let removed = try await store.clearUnpinned(confirming: plan)
        XCTAssertEqual(Set(removed), [ordinary, protected])
        let rows = try await query.recent()
        XCTAssertEqual(rows.map(\.id), [pinned])
    }

    func testAReplacementWithTheSameCountRequiresNewConfirmation() async throws {
        let first = try await insertTextItem("one")
        let plan = try await store.planUnpinnedClear()
        try await store.delete(id: first)
        let second = try await insertTextItem("two")
        do {
            _ = try await store.clearUnpinned(confirming: plan)
            XCTFail("Stale consent must not clear a replacement")
        } catch ClipStore.ClearFailure.historyChanged {}
        let rows = try await query.recent()
        XCTAssertEqual(rows.map(\.id), [second])
    }

    func testProtectionChangeRequiresNewConfirmation() async throws {
        let id = try await insertTextItem("fixture")
        let plan = try await store.planUnpinnedClear()
        _ = try await store.reclassifyAsCredential(id: id)
        do {
            _ = try await store.clearUnpinned(confirming: plan)
            XCTFail("A change of protection must invalidate the plan")
        } catch ClipStore.ClearFailure.historyChanged {}
        let remaining = try await query.count()
        XCTAssertEqual(remaining, 1)
    }

    func testRevocationAtCommitRollsBackTheWholeClear() async throws {
        try await insertTextItem("first")
        try await insertTextItem("second")
        let plan = try await store.planUnpinnedClear()
        do {
            _ = try await store.clearUnpinned(confirming: plan, ifCurrent: Self.validForChecks(2))
            XCTFail("A cancelled confirmation must roll back")
        } catch is CancellationError {}
        let remaining = try await query.count()
        XCTAssertEqual(remaining, 2)
    }
}
