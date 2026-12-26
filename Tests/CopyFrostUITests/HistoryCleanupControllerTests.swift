// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import CryptoKit
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class HistoryCleanupControllerTests: XCTestCase {
    @MainActor
    private final class Gate: AuthGating {
        private(set) var reasons: [String] = []
        var allows = true
        var suspends = false
        private var waiting: CheckedContinuation<Bool, Never>?

        var attempts: Int { reasons.count }
        var isWaiting: Bool { waiting != nil }

        func authenticate(reason: String) async -> Bool {
            reasons.append(reason)
            guard suspends else { return allows }
            return await withCheckedContinuation { waiting = $0 }
        }

        func finish(_ value: Bool) {
            suspends = false
            waiting?.resume(returning: value)
            waiting = nil
        }
    }

    @MainActor
    private final class Host {
        let gate = Gate()
        let lifetime = ContentLifetime()
        var store: ClipStore?
        var settings = AppSettings.default
        var locked = false
        var allowsDeletion = true
        var shown = 0
        var closed = 0
        var committed: [HistoryCleanupReceipt] = []
        var onShow: () -> Void = {}

        init(store: ClipStore) {
            self.store = store
            settings.requireTouchIDOnOpen = false
            settings.requireTouchIDForCredentials = false
        }

        func lock() {
            locked = true
            lifetime.invalidate()
        }

        func makeController() -> HistoryCleanupController {
            HistoryCleanupController(host: .init(
                store: { self.store }, permission: { self.locked ? nil : self.lifetime.ticket() },
                settings: { self.settings }, gate: gate, allowsDeletion: { self.allowsDeletion },
                willShow: { self.shown += 1; self.onShow() }, didClose: { self.closed += 1 },
                onCommitted: { self.committed.append($0) }
            ))
        }
    }

    private var ordinary = UUID()
    private var other = UUID()
    private var protected = UUID()

    private func makeHost() async throws -> Host {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        func add(_ text: String, type: PrimaryType = .text) async throws -> UUID {
            let bytes = Data(text.utf8)
            let item = ClipItem(
                contentRefs: [.init(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
                primaryType: type, byteSize: bytes.count, contentHash: crypto.mac(bytes),
                encryption: .init(keyID: crypto.keyID)
            )
            try await store.insert(item)
            return item.id
        }
        ordinary = try await add("alpha fixture")
        other = try await add("beta fixture")
        protected = try await add("gamma fixture", type: .credential)
        return Host(store: store)
    }

    private func total(_ host: Host) async throws -> Int {
        try await XCTUnwrap(host.store).cleanupPreview(scope: .allRecords, ifCurrent: { true }).total
    }

    /// Reopening and unlocking start their own task.
    private func settle(_ controller: HistoryCleanupController, _ phase: HistoryCleanupController.Phase) async {
        _ = await reachedTestGate { controller.phase == phase }
    }

    private func drain() async {
        for _ in 0..<50 { await Task.yield() }
    }

    func testNoModelExistsUntilTheOpenPromptSucceeds() async throws {
        let host = try await makeHost()
        host.settings.requireTouchIDOnOpen = true
        host.gate.suspends = true
        let controller = host.makeController()
        let opening = Task { await controller.appear() }
        _ = await reachedTestGate { host.gate.isWaiting }
        XCTAssertEqual(controller.phase, .authorizing)
        XCTAssertNil(controller.model)
        XCTAssertFalse(controller.isOpen)
        XCTAssertEqual(host.shown, 0)
        host.gate.finish(true)
        await opening.value
        XCTAssertEqual(controller.phase, .open)
        XCTAssertNotNil(controller.model)
        XCTAssertTrue(controller.isOpen)
        XCTAssertEqual(host.shown, 1)
        XCTAssertEqual(host.gate.reasons, ["review clipboard history for cleanup"])
    }

    func testADeniedPromptRefusesWithoutLoadingRecords() async throws {
        let host = try await makeHost()
        host.settings.requireTouchIDOnOpen = true
        host.gate.allows = false
        let controller = host.makeController()
        await controller.appear()
        XCTAssertEqual(controller.phase, .refused)
        XCTAssertNil(controller.model)
        XCTAssertEqual(host.shown, 0)
        XCTAssertEqual(host.gate.attempts, 1)
    }

    func testUnlockIsTheOnlyRetryThatPromptsAgain() async throws {
        let host = try await makeHost()
        host.settings.requireTouchIDOnOpen = true
        host.gate.allows = false
        let controller = host.makeController()
        controller.unlock()
        await drain()
        XCTAssertEqual(host.gate.attempts, 0)

        await controller.appear()
        XCTAssertEqual(controller.phase, .refused)
        controller.protectionEnded()
        controller.windowOpened()
        await drain()
        XCTAssertEqual(host.gate.attempts, 1)

        host.gate.allows = true
        controller.unlock()
        await settle(controller, .open)
        XCTAssertNotNil(controller.model)
        XCTAssertEqual(host.gate.attempts, 2)
        controller.unlock()
        await drain()
        XCTAssertEqual(host.gate.attempts, 2)
    }

    func testSettingsThatChangeDuringThePromptVoidIt() async throws {
        let host = try await makeHost()
        host.settings.requireTouchIDOnOpen = true
        host.gate.suspends = true
        let controller = host.makeController()
        let opening = Task { await controller.appear() }
        _ = await reachedTestGate { host.gate.isWaiting }
        host.settings.requireTouchIDForCredentials = true
        host.gate.finish(true)
        await opening.value
        XCTAssertNil(controller.model)
        XCTAssertEqual(controller.phase, .refused)
    }

    func testEndingProtectionNeverRaisesAPrompt() async throws {
        for gated in [true, false] {
            let host = try await makeHost()
            host.settings.requireTouchIDOnOpen = gated
            host.locked = true
            let controller = host.makeController()
            await controller.appear()
            XCTAssertEqual(controller.phase, .closed)
            host.locked = false
            controller.protectionEnded()
            await settle(controller, gated ? .refused : .open)
            XCTAssertEqual(controller.model == nil, gated)
            XCTAssertEqual(host.gate.attempts, 0)
        }
        let host = try await makeHost()
        let controller = host.makeController()
        controller.protectionEnded()
        await drain()
        XCTAssertEqual(controller.phase, .closed)
        XCTAssertNil(controller.model, "a pane that is not on screen stays empty")
    }

    func testClosingDuringThePromptLeavesNoModelEvenIfThePromptSucceeds() async throws {
        let host = try await makeHost()
        host.settings.requireTouchIDOnOpen = true
        host.gate.suspends = true
        let controller = host.makeController()
        let opening = Task { await controller.appear() }
        _ = await reachedTestGate { host.gate.isWaiting }
        controller.close()
        host.gate.finish(true)
        await opening.value
        XCTAssertNil(controller.model)
        XCTAssertEqual(controller.phase, .closed)
        XCTAssertEqual(host.shown, 0)
    }

    func testCloseEmptiesTheModelAndReportsIt() async throws {
        let host = try await makeHost()
        let controller = host.makeController()
        await controller.appear()
        let model = try XCTUnwrap(controller.model)
        model.filters.scope.query = "fixture"
        await model.load()
        model.beginReview()
        XCTAssertNotNil(model.preview)
        XCTAssertNotNil(model.review)
        controller.close()
        XCTAssertNil(model.preview)
        XCTAssertNil(model.review)
        XCTAssertTrue(model.selected.isEmpty)
        XCTAssertEqual(model.filters.scope, HistoryCleanupScope())
        XCTAssertTrue(model.restricted)
        XCTAssertNil(controller.model)
        XCTAssertEqual(controller.phase, .closed)
        XCTAssertEqual(host.closed, 1)
        controller.close()
        XCTAssertEqual(host.closed, 1)
    }

    func testLockedOrMaskedHistoryStaysClosedAndNeverPrompts() async throws {
        let host = try await makeHost()
        host.settings.requireTouchIDOnOpen = true
        host.locked = true
        let controller = host.makeController()
        await controller.appear()
        controller.windowOpened()
        await drain()
        XCTAssertEqual(controller.phase, .closed)
        XCTAssertNil(controller.model)
        XCTAssertEqual(host.gate.attempts, 0)
        XCTAssertEqual(host.shown, 0)
    }

    func testMaskingThatStartsWithThePaneLeavesItClosed() async throws {
        for appCloses in [false, true] {
            let host = try await makeHost()
            let controller = host.makeController()
            host.onShow = {
                host.lock()
                if appCloses { controller.close() }
            }
            await controller.appear()
            XCTAssertEqual(host.shown, 1)
            XCTAssertNil(controller.model)
            XCTAssertEqual(controller.phase, .closed)
            XCTAssertEqual(host.closed, 1, "the recording check that was started is stopped again")
            host.onShow = {}
        }
    }

    func testAMissingStoreIsRefused() async throws {
        let host = try await makeHost()
        host.store = nil
        let controller = host.makeController()
        await controller.appear()
        XCTAssertNil(controller.model)
        XCTAssertEqual(controller.phase, .refused)
    }

    func testDisappearingClosesAndAReopenedWindowOnlyRestoresAPresentedPane() async throws {
        let host = try await makeHost()
        host.settings.requireTouchIDOnOpen = true
        let controller = host.makeController()
        controller.windowOpened()
        await drain()
        XCTAssertEqual(host.gate.attempts, 0)

        await controller.appear()
        XCTAssertTrue(controller.isPresented)
        controller.close()
        XCTAssertNil(controller.model)
        controller.windowOpened()
        await settle(controller, .open)
        XCTAssertNotNil(controller.model)
        XCTAssertEqual(host.gate.attempts, 2)

        controller.disappear()
        XCTAssertFalse(controller.isPresented)
        XCTAssertNil(controller.model)
        XCTAssertEqual(controller.phase, .closed)
        controller.windowOpened()
        await drain()
        XCTAssertNil(controller.model)
        XCTAssertEqual(host.gate.attempts, 2)
    }

    func testAClosedWindowStaysEmptyWhenProtectionEndsBehindIt() async throws {
        let host = try await makeHost()
        let controller = host.makeController()
        await controller.appear()
        let model = try XCTUnwrap(controller.model)
        await model.load()
        XCTAssertTrue(controller.isOnScreen)

        controller.windowClosed()
        XCTAssertNil(model.preview)
        XCTAssertNil(controller.model)
        XCTAssertFalse(controller.isOnScreen)
        XCTAssertEqual(host.closed, 1)
        controller.protectionEnded()
        controller.unlock()
        await drain()
        XCTAssertNil(controller.model, "Settings keeps its views, but nobody can see them")

        controller.windowOpened()
        await settle(controller, .open)
        XCTAssertNotNil(controller.model)
    }

    /// Stopping the recording check resets the mask, which would open the pane again and start over.
    func testAMaskedPaneStaysOnScreenAndLeavingItStillEndsTheRecordingCheck() async throws {
        let host = try await makeHost()
        let controller = host.makeController()
        await controller.appear()
        controller.close()
        XCTAssertTrue(controller.isOnScreen)
        XCTAssertEqual(host.closed, 1)
        controller.disappear()
        XCTAssertFalse(controller.isOnScreen)
        XCTAssertEqual(host.closed, 2)
    }

    func testChangedSettingsReloadThePreviewAndKeepFiltersAndUncheckedRows() async throws {
        let host = try await makeHost()
        let controller = host.makeController()
        await controller.appear()
        let model = try XCTUnwrap(controller.model)
        model.filters.scope.query = "fixture"
        await model.load()
        model.select(ordinary, checked: false)
        let filters = model.filters
        let generation = model.generation
        controller.settingsChanged()
        XCTAssertTrue(controller.model === model, "a settings change never closes the pane")
        XCTAssertNil(model.preview)
        XCTAssertNotEqual(model.generation, generation)
        await model.load()
        XCTAssertEqual(model.filters, filters)
        XCTAssertEqual(model.selected, [other])
    }

    func testARevokedSessionReopensWithTheSameChoicesWhenNoPromptIsNeeded() async throws {
        let host = try await makeHost()
        let controller = host.makeController()
        await controller.appear()
        let old = try XCTUnwrap(controller.model)
        old.filters.scope.query = "fixture"
        old.filters.scope.types = [.text]
        await old.load()
        old.select(ordinary, checked: false)
        let filters = old.filters

        host.lifetime.invalidate()
        old.checkAccess()
        _ = await reachedTestGate { controller.model != nil && controller.model !== old }
        XCTAssertTrue(old.restricted)
        XCTAssertNil(old.preview)
        XCTAssertEqual(controller.phase, .open)
        let model = try XCTUnwrap(controller.model)
        XCTAssertEqual(model.filters, filters)
        await model.load()
        XCTAssertEqual(model.selected, [other])
        XCTAssertEqual(host.gate.attempts, 0)
    }

    func testARevokedSessionIsRefusedWhenOpeningNeedsAPrompt() async throws {
        let host = try await makeHost()
        host.settings.requireTouchIDOnOpen = true
        let controller = host.makeController()
        await controller.appear()
        let old = try XCTUnwrap(controller.model)
        await old.load()
        host.lifetime.invalidate()
        old.checkAccess()
        await settle(controller, .refused)
        XCTAssertNil(controller.model)
        XCTAssertNil(old.preview)
        XCTAssertEqual(host.gate.attempts, 1)
    }

    /// Opens the pane and takes a review of one protected record to its last confirmation.
    private func protectedReview(_ host: Host) async throws -> (HistoryCleanupController, HistoryCleanupModel) {
        let controller = host.makeController()
        await controller.appear()
        let model = try XCTUnwrap(controller.model)
        await model.load()
        model.selectMatches(false)
        model.select(protected, checked: true)
        model.beginReview()
        model.reviewProtected()
        XCTAssertTrue(model.canCommit)
        return (controller, model)
    }

    func testProtectedDeletionAuthorizesSeparatelyFromOpening() async throws {
        for gatedOpen in [false, true] {
            let host = try await makeHost()
            host.settings.requireTouchIDOnOpen = gatedOpen
            host.settings.requireTouchIDForCredentials = true
            // The model holds its controller weakly, so the test has to keep it.
            let (controller, model) = try await protectedReview(host)
            let opening = gatedOpen ? ["review clipboard history for cleanup"] : []
            XCTAssertEqual(host.gate.reasons, opening)
            host.gate.allows = false
            await model.commit()
            XCTAssertEqual(host.gate.reasons, opening + ["delete selected protected items from History"])
            XCTAssertTrue(host.committed.isEmpty)
            let kept = try await total(host)
            XCTAssertEqual(kept, 3)

            host.gate.allows = true
            model.reviewProtected()
            await model.commit()
            XCTAssertEqual(host.gate.attempts, opening.count + 2)
            XCTAssertEqual(host.committed.map(\.removedIDs), [[protected]])
            let remaining = try await total(host)
            XCTAssertEqual(remaining, 2)
            XCTAssertTrue(controller.model === model)
        }
    }

    func testARefusedDeletionPermissionDeletesNothing() async throws {
        let host = try await makeHost()
        host.settings.requireTouchIDForCredentials = true
        let (controller, model) = try await protectedReview(host)
        host.allowsDeletion = false
        await model.commit()
        XCTAssertEqual(host.gate.attempts, 0)
        XCTAssertTrue(host.committed.isEmpty)
        XCTAssertNil(model.receipt)
        XCTAssertTrue(controller.model === model, "the records may stay on screen")
        let remaining = try await total(host)
        XCTAssertEqual(remaining, 3)
    }

    func testPermissionWithdrawnOrTheWindowLockedDuringTheDeletionPromptDeletesNothing() async throws {
        for locks in [false, true] {
            let host = try await makeHost()
            host.settings.requireTouchIDForCredentials = true
            let (controller, model) = try await protectedReview(host)
            host.gate.suspends = true
            let deleting = Task { await model.commit() }
            _ = await reachedTestGate { host.gate.isWaiting }
            if locks {
                host.lock()
                controller.close()
            } else {
                host.allowsDeletion = false
            }
            host.gate.finish(true)
            await deleting.value
            XCTAssertTrue(host.committed.isEmpty)
            XCTAssertNil(model.receipt)
            let remaining = try await total(host)
            XCTAssertEqual(remaining, 3)
        }
    }
}
