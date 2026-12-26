// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

final class HistoryCleanupDeletionTests: ClipStoreTestCase {
    private func deleteSelection(
        _ ids: [UUID], ifCurrent: @escaping @Sendable () -> Bool = { true }
    ) async throws -> [UUID] {
        let storage = try XCTUnwrap(store)
        return try await storage.writeIfCurrent(ifCurrent) { db in
            try storage.deleteItems(ids: ids.map(\.uuidString), in: db)
        }
    }

    private func remainingIDs() async throws -> Set<UUID> {
        let rows = try await query.recent(includePreviews: false)
        return Set(rows.map(\.id))
    }

    func testMissingSelectedIDRefusesEntireDeletionEvenAfterSameCountReplacement() async throws {
        let first = try await insertTextItem("first")
        let second = try await insertTextItem("second")
        let selection = [first, second]
        let removed = try await store.delete(id: second)
        XCTAssertTrue(removed)
        let replacement = try await insertTextItem("replacement")

        do {
            _ = try await deleteSelection(selection)
            XCTFail("A missing selected ID must invalidate the entire deletion")
        } catch ClipStore.ClearFailure.historyChanged {}

        let remaining = try await remainingIDs()
        XCTAssertEqual(remaining, [first, replacement])
    }

    func testDuplicateIDRefusesDeletionInsteadOfReportingTwoRemovals() async throws {
        let id = try await insertTextItem("once")
        do {
            _ = try await deleteSelection([id, id])
            XCTFail("An invalid selection must not count the same record twice")
        } catch ClipStore.ClearFailure.historyChanged {}

        let remaining = try await remainingIDs()
        XCTAssertEqual(remaining, [id])
    }

    func testExactSelectionRemovesOnlyCheckedIDsAndReportsEachOnce() async throws {
        let first = try await insertTextItem("first")
        let unchecked = try await insertTextItem("unchecked")
        let second = try await insertTextItem("second")
        let pin = try await insertTextItem("pin", pinned: true)

        let removed = try await deleteSelection([first, second])
        XCTAssertEqual(removed.count, 2)
        XCTAssertEqual(Set(removed), [first, second])
        let remaining = try await remainingIDs()
        XCTAssertEqual(remaining, [unchecked, pin])
    }

    func testPermissionRevokedBeforeCommitRollsBackEverySelectedRow() async throws {
        let first = try await insertTextItem("first")
        let second = try await insertTextItem("second")
        do {
            _ = try await deleteSelection([first, second], ifCurrent: Self.validForChecks(2))
            XCTFail("Revoking permission before commit must cancel the deletion")
        } catch is CancellationError {}

        let remaining = try await remainingIDs()
        XCTAssertEqual(remaining, [first, second])
    }
}
