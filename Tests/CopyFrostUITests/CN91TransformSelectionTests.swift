// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import GRDB
import XCTest
@testable import CopyFrostUI

@MainActor
final class CN91TransformSelectionTests: XCTestCase {
    func testTransformCannotAdoptAChangedSelectionEvenAfterReselection() async throws {
        let fixture = try CN91DeliveryFixture()
        let vm = fixture.model
        let first = try await fixture.insert(.text, sample: "First")
        let other = try await fixture.insert(.text, sample: "Other")
        await vm.reload()
        vm.select(first)
        var started = false
        vm.beginDelivery = { [weak vm] in
            started = true
            vm?.select(other)
            vm?.select(first)
            return nil
        }
        vm.pasteSelected(asPlainText: false, transform: fixture.trim)
        XCTAssertTrue(started)
        XCTAssertEqual(vm.selectedID, first)
        XCTAssertTrue(fixture.pastes.isEmpty)
    }

    func testTransformCannotApproveANewerRevisionOrPendingSearch() async throws {
        let fixture = try CN91DeliveryFixture()
        let vm = fixture.model
        let id = try await fixture.insert(.text)
        await vm.reload()
        let original = try XCTUnwrap(vm.rows.first)
        let revision = try XCTUnwrap(original.revision)
        try await fixture.store.setPinned(true, id: id, now: Date())
        await vm.reload()
        let replacement = try XCTUnwrap(vm.rows.first)
        XCTAssertEqual(replacement.id, id)
        XCTAssertNotEqual(replacement.revision, revision)

        vm.rows = [original]
        vm.beginDelivery = { [weak vm] in
            vm?.rows = [replacement]
            return nil
        }
        vm.reviewRowTransform(fixture.trim, id: id, revision: revision)
        XCTAssertEqual(vm.rows.first?.revision, replacement.revision)
        XCTAssertTrue(fixture.pastes.isEmpty)

        vm.beginDelivery = { [weak vm] in
            vm?.searchText = "different results"
            return nil
        }
        vm.pasteSelected(asPlainText: false, transform: fixture.trim)
        XCTAssertFalse(vm.hasCurrentResults)
        XCTAssertTrue(fixture.pastes.isEmpty)
    }

    func testIntentForUnchangedRowUsesDisplayedRevisionAndRunsOnce() async throws {
        let fixture = try CN91DeliveryFixture()
        let vm = fixture.model
        let id = try await fixture.insert(.text)
        await vm.reload()
        let revision = try XCTUnwrap(vm.rows.first?.revision)
        vm.reviewRowTransform(fixture.trim, id: id, revision: UUID())
        XCTAssertEqual(fixture.intents, 0)
        vm.reviewRowTransform(fixture.trim, id: id, revision: revision)
        XCTAssertEqual(fixture.intents, 1)
        XCTAssertEqual(fixture.pastes.count, 1)
        XCTAssertEqual(fixture.pastes.first?.id, id)
        XCTAssertEqual(fixture.pastes.first?.transform, fixture.trim)
        XCTAssertNil(vm.deliveryApproval)
    }

    func testReplacementCannotReuseApprovalAfterSelectionChangesAndReturns() async throws {
        let fixture = try CN91DeliveryFixture()
        let vm = fixture.model
        let id = try await fixture.insert(.text, sample: "  First  ")
        let other = try await fixture.insert(.text, sample: "Other")
        await vm.reload()
        let revision = try XCTUnwrap(vm.rows.first { $0.id == id }?.revision)
        vm.reviewRowTransform(fixture.trim, id: id, revision: revision)
        let original = try XCTUnwrap(fixture.approval)
        XCTAssertTrue(original())
        vm.select(other)
        vm.select(id)
        XCTAssertFalse(original())
        do {
            _ = try await fixture.store.replaceText(id: id, revision: revision, text: "First", ifCurrent: original)
            XCTFail("Stale approval reached replacement")
        } catch is CancellationError {}

        vm.reviewRowTransform(fixture.trim, id: id, revision: revision)
        let confirmed = try XCTUnwrap(fixture.approval)
        XCTAssertTrue(confirmed())
        let saved = try await fixture.store.replaceText(id: id, revision: revision, text: "First", ifCurrent: confirmed)
        XCTAssertTrue(saved)
        await vm.reload()
        XCTAssertFalse(confirmed())
        XCTAssertNotEqual(vm.rows.first { $0.id == id }?.revision, revision)
    }

    func testConfirmationDoesNotSurviveContextChangeOrRestart() async throws {
        let fixture = try CN91DeliveryFixture()
        let vm = fixture.model
        let id = try await fixture.insert(.text)
        await vm.reload()
        let revision = try XCTUnwrap(vm.rows.first?.revision)
        vm.reviewRowTransform(fixture.trim, id: id, revision: revision)
        let original = try XCTUnwrap(fixture.approval)
        vm.select(id)
        XCTAssertTrue(original())
        vm.searchText = "another query"
        vm.searchText = ""
        XCTAssertFalse(original())

        vm.reviewRowTransform(fixture.trim, id: id, revision: revision)
        let confirmed = try XCTUnwrap(fixture.approval)
        XCTAssertTrue(confirmed())
        vm.panelDidHide()
        vm.requestOpen()
        XCTAssertFalse(confirmed())
    }

    func testAnotherMenuCannotInheritPendingTransform() async throws {
        let fixture = try await interruptPopoverRead { vm in
            vm.menuDidClose()
            vm.menuDidShow()
        }
        XCTAssertTrue(fixture.pastes.isEmpty)
        XCTAssertNil(fixture.model.lastTransformID)
    }

    func testMenuSelectionChangeRevokesPendingTransform() async throws {
        let fixture = try await interruptPopoverRead { $0.menuSelectionDidChange() }
        XCTAssertTrue(fixture.pastes.isEmpty)
        XCTAssertNil(fixture.model.lastTransformID)
    }

    func testOpeningHistoryDuringMenuReadCancelsTransform() async throws {
        let fixture = try await interruptPopoverRead { vm in
            vm.menuDidClose()
            vm.requestOpen()
        }
        XCTAssertTrue(fixture.pastes.isEmpty)
        XCTAssertNil(fixture.model.lastTransformID)
    }

    func testExpectedMenuDismissalPreservesApprovedTransform() async throws {
        let fixture = try await interruptPopoverRead { $0.menuDidClose() }
        XCTAssertEqual(fixture.pastes.count, 1)
        XCTAssertEqual(fixture.pastes.first?.transform, fixture.trim)
        XCTAssertEqual(fixture.model.lastTransformID, fixture.trim)
        let approved = try XCTUnwrap(fixture.approval)
        XCTAssertTrue(approved())
        fixture.model.menuDidShow()
        XCTAssertFalse(approved())
    }

    private func interruptPopoverRead(
        _ change: @escaping @MainActor (HistoryPanelViewModel) -> Void
    ) async throws -> CN91DeliveryFixture {
        let fixture = try CN91DeliveryFixture()
        let vm = fixture.model
        let id = try await fixture.insert(.text)
        await vm.reload()
        let revision = try XCTUnwrap(vm.rows.first?.revision)
        vm.panelDidHide()
        vm.menuDidShow()

        // Hold the serial database queue until the menu command suspends in deliveryRow.
        let (started, signal) = AsyncStream<Void>.makeStream()
        let release = DispatchSemaphore(value: 0)
        let store = fixture.store
        let blocker = Task {
            defer { signal.finish() }
            try await store.dbQueue.read { _ in
                signal.yield(())
                XCTAssertEqual(release.wait(timeout: .now() + 5), .success)
            }
        }
        for await _ in started { break }
        let transition = Task { @MainActor in
            XCTAssertEqual(fixture.intents, 1)
            change(vm)
            release.signal()
        }
        await vm.pasteFromPopover(id: id, transform: fixture.trim, expectedRevision: revision)
        await transition.value
        try await blocker.value
        return fixture
    }
}
