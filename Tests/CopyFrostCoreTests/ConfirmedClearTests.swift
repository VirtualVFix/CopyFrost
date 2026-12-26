// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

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
}
