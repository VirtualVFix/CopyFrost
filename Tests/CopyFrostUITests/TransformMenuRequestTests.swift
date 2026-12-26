// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CryptoKit
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

extension SettingsHeadingTests {
    func testSettingsRoutesOnlyPinnedTransformsToTheMenu() throws {
        var events: [String] = []
        for section in [SettingsSection.filters, .transforms] {
            let view = SettingsView(settings: .constant(.default),
                                    onOpenHistory: { events.append("history") },
                                    onPreviewTransforms: { events.append("menu") })
            let pane = try XCTUnwrap(view.libraryPane(for: section))
            let open = try XCTUnwrap(pane.selection.onPreview)
            open()
            let blocked = SettingsView(settings: .constant(.default), contentBlocked: true)
            XCTAssertNil(blocked.libraryPane(for: section))
        }
        XCTAssertEqual(events, ["history", "menu"])
    }
}

@MainActor
final class TransformMenuRequestTests: XCTestCase {
    private func fixture(pane: Bool = false, gate: AuthGating? = nil) throws
        -> (HistoryPanelViewModel, PreviewController, ClipStore, CryptoBox) {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        var settings = AppSettings.default
        settings.previewPaneEnabled = pane
        settings.peekOnClick = false
        settings.pasteOnSelect = true
        settings.requireTouchIDForCredentials = true
        let vm = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto),
                                       settings: settings, authGate: gate,
                                       onSettingsChange: { _ in XCTFail("Unexpected settings write") },
                                       onPaste: { _, _, _ in XCTFail("Unexpected delivery") },
                                       onCopy: { _ in XCTFail("Unexpected copy") },
                                       availableTransforms: [.builtin(.trimWhitespace)])
        let controller = PreviewController()
        controller.bind(to: vm)
        controller.saveText = { _, _ in XCTFail("Unexpected save"); return false }
        return (vm, controller, store, crypto)
    }

    private func insert(_ store: ClipStore, _ crypto: CryptoBox, type: PrimaryType = .text) async throws {
        let data = Data(UUID().uuidString.utf8)
        let ref = ContentRef(uti: type == .image ? PasteboardUTI.png : PasteboardUTI.utf8PlainText,
                             storage: .inline(data), byteSize: data.count)
        try await store.insert(ClipItem(contentRefs: [ref], primaryType: type, byteSize: data.count,
                                        contentHash: crypto.mac(data), encryption: EncryptionMetadata(keyID: crypto.keyID)))
    }

    private func openLockedPreview(_ vm: HistoryPanelViewModel, using controller: PreviewController) {
        vm.settings.requireTouchIDOnOpen = true
        vm.settings.quickStripMode = true
        vm.setLocked(true)
        vm.requestOpen()
        vm.requestUnlock()
        vm.requestTransformMenu(using: controller)
    }

    func testPreviewInHistorySurvivesOnlyItsOpeningUnlock() async throws {
        let gate = HistoryPanelLockTests.BlockingAuthGate(result: true)
        let (vm, controller, store, crypto) = try fixture(gate: gate)
        try await insert(store, crypto)
        openLockedPreview(vm, using: controller)
        let saved = vm.settings
        XCTAssertTrue(saved.quickStripMode)
        let attempt = try XCTUnwrap(vm.unlockTask)
        guard await reachedTestGate({ gate.isWaiting }) else { return }
        XCTAssertTrue(vm.isLocked)
        XCTAssertTrue(vm.rows.isEmpty)
        XCTAssertNil(vm.detail)
        XCTAssertNil(vm.peekedID)
        XCTAssertNil(vm.transformMenuRequest)
        gate.release()
        await attempt.value

        XCTAssertFalse(vm.isLocked)
        XCTAssertEqual(vm.settings, saved)
        XCTAssertEqual(vm.displayMode, .full)
        let row = try XCTUnwrap(vm.rows.first)
        XCTAssertEqual(vm.peekedID, row.id)
        let request = try XCTUnwrap(vm.transformMenuRequest)
        let presented = await vm.takeTransformMenuRequest(request, for: row, using: controller)
        XCTAssertTrue(presented)
        XCTAssertNil(vm.transformMenuRequest)
        XCTAssertNil(vm.lastTransformID)

        vm.panelDidHide()
        vm.setLocked(true)
        vm.requestOpen()
        vm.requestUnlock()
        guard await reachedTestGate({ gate.isWaiting }) else { return }
        gate.release()
        await vm.unlockTask?.value
        XCTAssertEqual(vm.displayMode, .strip)
        XCTAssertNil(vm.transformMenuRequest)
        XCTAssertNil(vm.peekedID)
    }

    func testDeniedPreviewDoesNotSurviveUnlockButtonRetry() async throws {
        let gate = HistoryPanelLockTests.FakeAuthGate(result: false)
        let (vm, controller, store, crypto) = try fixture(gate: gate)
        defer { withExtendedLifetime(controller) {} }
        try await insert(store, crypto)
        openLockedPreview(vm, using: controller)
        await vm.unlockTask?.value
        XCTAssertTrue(vm.isLocked)
        XCTAssertTrue(vm.rows.isEmpty)
        XCTAssertNil(vm.transformMenuRequest)
        gate.result = true
        vm.requestUnlock()
        await vm.unlockTask?.value
        XCTAssertFalse(vm.isLocked)
        XCTAssertEqual(vm.rows.count, 1)
        XCTAssertEqual(vm.displayMode, .strip)
        XCTAssertNil(vm.transformMenuRequest)
        XCTAssertNil(vm.peekedID)
    }

    func testCancelledPreviewCannotReturnAfterHideOrRelock() async throws {
        for hide in [true, false] {
            let gate = HistoryPanelLockTests.BlockingAuthGate(result: true)
            let (vm, controller, store, crypto) = try fixture(gate: gate)
            defer { withExtendedLifetime(controller) {} }
            try await insert(store, crypto)
            openLockedPreview(vm, using: controller)
            let attempt = try XCTUnwrap(vm.unlockTask)
            guard await reachedTestGate({ gate.isWaiting }) else { return }
            if hide { vm.panelDidHide() } else { vm.setLocked(true, sessionLocked: true) }
            gate.release()
            await attempt.value
            XCTAssertTrue(attempt.isCancelled)
            XCTAssertTrue(vm.isLocked)
            XCTAssertTrue(vm.rows.isEmpty)
            XCTAssertNil(vm.transformMenuRequest)
            vm.requestOpen()
            vm.requestUnlock()
            guard await reachedTestGate({ gate.isWaiting }) else { return }
            gate.release()
            await vm.unlockTask?.value
            XCTAssertFalse(vm.isLocked)
            XCTAssertEqual(vm.displayMode, .strip)
            XCTAssertNil(vm.transformMenuRequest)
            XCTAssertNil(vm.peekedID)
        }
    }

    func testInvalidatedPreviewDoesNotWaitForAnotherSelection() async throws {
        for invalidate in [true, false] {
            let gate = HistoryPanelLockTests.BlockingAuthGate(result: true)
            let (vm, controller, store, crypto) = try fixture(gate: gate)
            defer { withExtendedLifetime(controller) {} }
            try await insert(store, crypto, type: invalidate ? .text : .credential)
            openLockedPreview(vm, using: controller)
            guard await reachedTestGate({ gate.isWaiting }) else { return }
            if invalidate {
                vm.isMaskedForRecording = true
                vm.isMaskedForRecording = false
            }
            gate.release()
            await vm.unlockTask?.value
            XCTAssertFalse(vm.isLocked)
            if invalidate { XCTAssertEqual(vm.displayMode, .strip) }
            XCTAssertNil(vm.peekedID)
            XCTAssertNil(vm.transformMenuRequest)
            XCTAssertTrue(vm.revealedContent.isEmpty)
            try await insert(store, crypto)
            await vm.reload()
            vm.select(try XCTUnwrap(vm.rows.first { !$0.isProtected }).id)
            XCTAssertNil(vm.transformMenuRequest)
        }
    }

    func testOldRevealCannotSupplyAnOpeningGrantOrMenu() async throws {
        let gate = HistoryPanelLockTests.QueueingAuthGate(result: true)
        let (vm, controller, store, crypto) = try fixture(gate: gate)
        defer { withExtendedLifetime(controller) {} }
        try await insert(store, crypto, type: .credential)
        await vm.reload()
        let secret = try XCTUnwrap(vm.rows.first)
        vm.toggleReveal(rowID: secret.id)
        let reveal = try XCTUnwrap(vm.revealTask)
        guard await reachedTestGate({ gate.waitingCount == 1 }) else { return }
        openLockedPreview(vm, using: controller)
        guard await reachedTestGate({ gate.waitingCount == 2 }) else { gate.release(0); return }
        gate.release(0)
        await reveal.value
        XCTAssertTrue(vm.isLocked)
        XCTAssertTrue(vm.isAuthenticating)
        XCTAssertTrue(vm.revealedContent.isEmpty)
        XCTAssertTrue(vm.rows.isEmpty)
        gate.release(0)
        await vm.unlockTask?.value
        XCTAssertFalse(vm.isLocked)
        XCTAssertEqual(vm.displayMode, .strip)
        XCTAssertFalse(vm.isRevealed(secret.id))
        XCTAssertNil(vm.transformMenuRequest)
    }

    func testFirstLoadAndRepeatUseTheSelectedPreviewOnceWithoutDelivery() async throws {
        for pane in [false, true] {
            let (vm, controller, store, crypto) = try fixture(pane: pane)
            try await insert(store, crypto)
            let settings = vm.settings
            vm.requestTransformMenu(using: controller)
            await vm.reload()
            let row = try XCTUnwrap(vm.rows.first)
            XCTAssertEqual(vm.selectedID, row.id)
            XCTAssertEqual(vm.peekedID, pane ? nil : row.id)
            let first = try XCTUnwrap(vm.transformMenuRequest)
            vm.requestTransformMenu(using: controller)
            let second = try XCTUnwrap(vm.transformMenuRequest)
            let superseded = await vm.takeTransformMenuRequest(first, for: row, using: controller)
            let current = await vm.takeTransformMenuRequest(second, for: row, using: controller)
            let replay = await vm.takeTransformMenuRequest(second, for: row, using: controller)
            XCTAssertFalse(superseded)
            XCTAssertTrue(current)
            XCTAssertFalse(replay)
            XCTAssertEqual(vm.peekedID, pane ? nil : row.id)
            XCTAssertEqual(vm.settings, settings)
            XCTAssertNil(vm.lastTransformID)
        }
    }

    func testNoRequestSurvivesEmptyOrProtectedFirstResultsOrHide() async throws {
        for type in [nil, PrimaryType.credential] {
            let (vm, controller, store, crypto) = try fixture()
            if let type { try await insert(store, crypto, type: type) }
            vm.requestTransformMenu(using: controller)
            await vm.reload()
            XCTAssertNil(vm.transformMenuRequest)
            XCTAssertNil(vm.peekedID)
            try await insert(store, crypto)
            await vm.reload()
            XCTAssertNil(vm.transformMenuRequest)
            vm.panelDidHide()
            vm.requestOpen()
            vm.requestTransformMenu(using: controller)
            vm.panelDidHide()
            vm.requestTransformMenu(using: controller)
            vm.requestOpen()
            await vm.reload()
            XCTAssertNil(vm.transformMenuRequest)
        }
    }

    func testNoEnabledTextTransformsLeavesThePeekClosed() async throws {
        let (vm, controller, store, crypto) = try fixture()
        try await insert(store, crypto)
        await vm.reload()
        vm.setAvailableTransforms([])
        vm.requestTransformMenu(using: controller)
        XCTAssertNil(vm.peekedID)
        XCTAssertNil(vm.transformMenuRequest)
        vm.setAvailableTransforms([.builtin(.trimWhitespace)])
        XCTAssertNil(vm.transformMenuRequest)
        vm.requestTransformMenu(using: controller)
        XCTAssertNotNil(vm.transformMenuRequest)
    }

    func testChangedSelectionRevisionSearchOrPresentationCannotReviveARequest() async throws {
        let (vm, controller, store, crypto) = try fixture()
        try await insert(store, crypto)
        try await insert(store, crypto)
        await vm.reload()
        let row = try XCTUnwrap(vm.rows.first)
        let other = try XCTUnwrap(vm.rows.last)
        XCTAssertNotEqual(row.id, other.id)
        let changed = HistoryRow(id: row.id, primaryType: .text, sourceBundleID: nil, sourceAppName: nil,
                                 capturedAt: row.capturedAt, expiresAt: nil, pinned: false, redacted: false,
                                 byteSize: 1, preview: "", labels: [], hasPlainText: true, revision: UUID())
        let transitions: [() -> Void] = [
            { vm.select(other.id); vm.select(row.id) },
            { vm.rows = [changed, other]; vm.rows = [row, other] },
            { vm.searchText = "synthetic"; vm.searchText = "" },
            { vm.closePeek(); vm.togglePeek() },
            { vm.displayMode = .strip; vm.expandToFull() }
        ]
        for change in transitions {
            vm.requestTransformMenu(using: controller)
            let request = try XCTUnwrap(vm.transformMenuRequest)
            change()
            let presented = await vm.takeTransformMenuRequest(request, for: row, using: controller)
            XCTAssertFalse(presented)
        }
        vm.requestTransformMenu(using: controller)
        let request = try XCTUnwrap(vm.transformMenuRequest)
        vm.isMaskedForRecording = true
        let masked = await vm.takeTransformMenuRequest(request, for: row, using: controller)
        XCTAssertFalse(masked)
        vm.requestTransformMenu(using: controller)
        XCTAssertNil(vm.transformMenuRequest)
        vm.setLocked(true)
        vm.requestTransformMenu(using: controller)
        XCTAssertNil(vm.transformMenuRequest)
    }

    func testDeletionBeforeTheViewRefreshesRejectsTheSelectedRevision() async throws {
        let (vm, controller, store, crypto) = try fixture(pane: true)
        try await insert(store, crypto)
        await vm.reload()
        let row = try XCTUnwrap(vm.rows.first)
        vm.requestTransformMenu(using: controller)
        let request = try XCTUnwrap(vm.transformMenuRequest)
        try await store.delete(id: row.id)
        XCTAssertTrue(row.isSelectedInPreview(vm))
        let presented = await vm.takeTransformMenuRequest(request, for: row, using: controller)
        XCTAssertFalse(presented)
        XCTAssertNil(vm.transformMenuRequest)
    }

    func testAuthenticationDoesNotQueueAMenuForTheNextSelection() async throws {
        let gate = HistoryPanelLockTests.BlockingAuthGate(result: false)
        let (vm, controller, store, crypto) = try fixture(gate: gate)
        try await insert(store, crypto, type: .credential)
        try await insert(store, crypto)
        await vm.reload()
        let secret = try XCTUnwrap(vm.rows.first { $0.isProtected })
        let text = try XCTUnwrap(vm.rows.first { !$0.isProtected })
        vm.toggleReveal(rowID: secret.id)
        guard await reachedTestGate({ gate.isWaiting }) else { return }
        let authentication = vm.revealTask
        vm.select(text.id)
        XCTAssertTrue(vm.isAuthenticating)
        vm.requestTransformMenu(using: controller)
        gate.release()
        await authentication?.value
        XCTAssertNil(vm.transformMenuRequest)
        XCTAssertNil(vm.peekedID)
        vm.requestTransformMenu(using: controller)
        XCTAssertNotNil(vm.transformMenuRequest)
    }

    func testEditingBlocksOpeningAndConsumptionWithoutDiscardingTheDraft() async throws {
        let (vm, controller, store, crypto) = try fixture(pane: true)
        try await insert(store, crypto)
        await vm.reload()
        let row = try XCTUnwrap(vm.rows.first)
        vm.requestTransformMenu(using: controller)
        let request = try XCTUnwrap(vm.transformMenuRequest)
        controller.startEdit(id: row.id, revision: try XCTUnwrap(row.revision))
        await controller.operation?.value
        controller.replaceDraft("Unfinished")
        let presented = await vm.takeTransformMenuRequest(request, for: row, using: controller)
        XCTAssertFalse(presented)
        vm.requestTransformMenu(using: controller)
        XCTAssertNil(vm.transformMenuRequest)
        XCTAssertTrue(controller.hasUnsavedChanges)
        XCTAssertFalse(controller.confirmDiscard)
    }

    func testBinarySelectionRequiresAMediaHandlerAndDoesNotRunIt() async throws {
        let (vm, controller, store, crypto) = try fixture()
        try await insert(store, crypto, type: .image)
        await vm.reload()
        let row = try XCTUnwrap(vm.rows.first)
        vm.requestTransformMenu(using: controller)
        XCTAssertNil(vm.transformMenuRequest)
        XCTAssertNil(vm.peekedID)
        vm.onActivityMedia = { _, _ in XCTFail("Unexpected media action") }
        vm.requestTransformMenu(using: controller)
        let request = try XCTUnwrap(vm.transformMenuRequest)
        let presented = await vm.takeTransformMenuRequest(request, for: row, using: controller)
        XCTAssertTrue(presented)
        XCTAssertTrue(ActivityMediaAction.dimensions.isSelected(row, in: vm))
    }
}
#endif
