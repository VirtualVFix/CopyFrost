// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import XCTest
import CryptoKit
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class PreviewControllerTests: XCTestCase {
    private func fixture(pane: Bool = true, protected: Bool = false, gate: AuthGating? = nil) async throws
        -> (HistoryPanelViewModel, PreviewController, HistoryRow, UUID) {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let data = Data("Synthetic editor input".utf8)
        let part = ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(data), byteSize: data.count)
        let item = ClipItem(contentRefs: [part], primaryType: protected ? .credential : .text,
                            byteSize: data.count, contentHash: crypto.mac(data),
                            encryption: EncryptionMetadata(keyID: crypto.keyID))
        try await store.insert(item)
        var settings = AppSettings.default
        settings.previewPaneEnabled = pane
        if gate != nil {
            settings.requireTouchIDForCredentials = true
            settings.credentialRevealPolicy = .everyTime
        }
        let vm = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto),
                                       settings: settings, authGate: gate,
                                       onPaste: { _, _, _ in XCTFail("Editing must not deliver") })
        await vm.reload()
        let row = try XCTUnwrap(vm.rows.first)
        let revision = try XCTUnwrap(row.revision)
        let controller = PreviewController()
        controller.bind(to: vm)
        controller.saveText = { _, _ in true }
        return (vm, controller, row, revision)
    }

    private func textRow(id: UUID = UUID(), revision: UUID = UUID(), expiresAt: Date? = nil,
                         redacted: Bool = false, unreadable: Bool = false) -> HistoryRow {
        HistoryRow(id: id, primaryType: .text, sourceBundleID: nil, sourceAppName: nil, capturedAt: Date(),
                   expiresAt: expiresAt, pinned: false, redacted: redacted, byteSize: 0, preview: "",
                   labels: [], unreadable: unreadable, hasPlainText: true, revision: revision)
    }

    func testCancellingStripEditRestoresOnlyTheOpeningPeek() async throws {
        for pane in [false, true] {
            for peek in [false, true] {
                let (vm, controller, row, _) = try await fixture(pane: pane)
                vm.rows.insert(textRow(), at: 0)
                vm.displayMode = .strip
                if peek { vm.togglePeek() }
                XCTAssertEqual(vm.peekedID, peek ? row.id : nil)
                vm.onEditItem = { controller.startEdit(id: $0, revision: $1) }
                vm.performMenuAction(.editItem, rowID: row.id)
                await controller.operation?.value
                XCTAssertNotNil(controller.draft)
                XCTAssertEqual(vm.displayMode, .strip, "The editor replaces the Peek under the same card")
                XCTAssertEqual(vm.peekedID, row.id)
                XCTAssertEqual(StripLayout.peekedCard(in: vm)?.id, row.id)

                XCTAssertTrue(controller.requestClose())
                XCTAssertNil(controller.draft)
                XCTAssertEqual(vm.displayMode, .strip)
                XCTAssertEqual(vm.selectedID, row.id)
                XCTAssertEqual(vm.peekedID, peek ? row.id : nil)
                await vm.detailTask?.value
                XCTAssertEqual(vm.detail?.id, peek ? row.id : nil)
            }
        }
    }

    func testCancellingFullHistoryEditKeepsOnlyAnExistingListPeek() async throws {
        for pane in [false, true] {
            for peek in [false, true] where !pane || !peek {
                let (vm, controller, row, revision) = try await fixture(pane: pane)
                if peek { vm.togglePeek() }
                controller.startEdit(id: row.id, revision: revision)
                await controller.operation?.value
                XCTAssertNotNil(controller.draft)
                XCTAssertTrue(controller.requestClose())
                XCTAssertEqual(vm.displayMode, .full)
                XCTAssertEqual(vm.selectedID, row.id)
                XCTAssertEqual(vm.peekedID, peek ? row.id : nil)
                await vm.detailTask?.value
                XCTAssertEqual(vm.detail?.id, pane || peek ? row.id : nil)
            }
        }
    }

    func testStripDraftEndsWhenItsItemChanges() async throws {
        enum Change: CaseIterable {
            case mask, lock, hide, remove, replace, expire, protect, unreadable, selectOther, selectAgain
        }
        for change in Change.allCases {
            let (vm, controller, row, revision) = try await fixture()
            vm.displayMode = .strip
            vm.togglePeek()
            controller.startEdit(id: row.id, revision: revision)
            await controller.operation?.value
            controller.replaceDraft("Unfinished")
            XCTAssertTrue(controller.hasUnsavedChanges)
            let other = textRow()
            switch change {
            case .mask: vm.isMaskedForRecording = true
            case .lock: vm.setLocked(true)
            case .hide: vm.panelDidHide()
            case .remove: vm.rows = []
            case .replace: vm.rows = [textRow(id: row.id)]
            case .expire: vm.rows = [textRow(id: row.id, revision: revision, expiresAt: .distantPast)]
            case .protect: vm.rows = [textRow(id: row.id, revision: revision, redacted: true)]
            case .unreadable: vm.rows = [textRow(id: row.id, revision: revision, unreadable: true)]
            case .selectOther, .selectAgain:
                vm.rows = [row, other]
                vm.select(other.id)
                if change == .selectAgain { vm.select(row.id) }
            }
            XCTAssertFalse(controller.canSave, "\(change)")
            controller.reconcile()
            XCTAssertFalse(controller.isEditing, "\(change)")
            XCTAssertNil(controller.draft, "\(change)")
            if [.mask, .lock, .hide, .selectOther, .selectAgain].contains(change) {
                XCTAssertNil(vm.peekedID, "\(change)")
                XCTAssertNil(vm.detail, "\(change)")
            }
            if [.remove, .expire].contains(change) { XCTAssertNil(StripLayout.peekedCard(in: vm), "\(change)") }
            if change == .selectOther { XCTAssertEqual(vm.selectedID, other.id) }
        }
    }

    func testDiscardingAStripDraftReturnsToTheSamePeek() async throws {
        let (vm, controller, row, revision) = try await fixture(pane: false)
        vm.displayMode = .strip
        vm.togglePeek()
        controller.startEdit(id: row.id, revision: revision)
        await controller.operation?.value
        controller.replaceDraft("Discard this draft")
        XCTAssertFalse(controller.requestClose())
        XCTAssertTrue(controller.confirmDiscard)
        XCTAssertTrue(controller.isEditing)
        controller.dismiss()
        XCTAssertNil(controller.draft)
        XCTAssertEqual(vm.displayMode, .strip)
        XCTAssertEqual(vm.peekedID, row.id)
        await vm.detailTask?.value
        XCTAssertEqual(vm.detail?.body, .text("Synthetic editor input"))
    }

    func testAFailedStripSaveKeepsTheDraftUnderItsCard() async throws {
        let (vm, controller, row, revision) = try await fixture(pane: false)
        controller.saveText = { _, _ in false }
        vm.displayMode = .strip
        vm.togglePeek()
        controller.startEdit(id: row.id, revision: revision)
        await controller.operation?.value
        controller.replaceDraft("Revised")
        controller.save()
        await controller.operation?.value
        XCTAssertTrue(controller.isEditing)
        XCTAssertNotNil(controller.issue)
        XCTAssertEqual(controller.draft?.text, "Revised")
        XCTAssertEqual(StripLayout.peekedCard(in: vm)?.id, row.id)
    }

    func testStripNeverEditsAProtectedItem() async throws {
        for pane in [false, true] {
            for peek in [false, true] {
                let gate = HistoryPanelLockTests.FakeAuthGate(result: true)
                let (vm, controller, row, revision) = try await fixture(pane: pane, protected: true, gate: gate)
                vm.displayMode = .strip
                if peek { vm.togglePeek() }
                vm.toggleReveal(rowID: row.id)
                await vm.revealTask?.value
                XCTAssertTrue(vm.isRevealed(row.id))
                func offersEdit(strip: Bool) -> String? {
                    RowMenuModel.sections(for: row, isLocked: false, revealed: true, strip: strip)
                        .flatMap { $0 }.first { $0.action == .editItem }?.title
                }
                XCTAssertNil(offersEdit(strip: true))
                XCTAssertEqual(offersEdit(strip: false), "Edit item\u{2026}")

                vm.onEditItem = { _, _ in XCTFail("The strip must not ask for an editor") }
                vm.performMenuAction(.editItem, rowID: row.id)
                controller.startEdit(id: row.id, revision: revision)
                XCTAssertFalse(controller.isEditing)
                XCTAssertNil(controller.operation)
                XCTAssertNil(controller.draft)
                XCTAssertEqual(vm.displayMode, .strip)
                XCTAssertEqual(vm.peekedID, peek ? row.id : nil)
                XCTAssertEqual(gate.reasons.count, 1, "Refusing asks for nothing")
            }
        }
    }

    func testStripPeekStaysMountedButInactiveWhileTheListReloads() async throws {
        let (vm, _, row, _) = try await fixture(pane: false)
        vm.displayMode = .strip
        vm.togglePeek()
        let access = PreviewActionAccess(row: row, recording: false, revealed: false)
        XCTAssertTrue(access.isCurrent(in: vm))
        vm.searchText = "pending"
        XCTAssertFalse(vm.hasCurrentResults)
        XCTAssertNil(StripLayout.selectedCard(in: vm))
        XCTAssertEqual(StripLayout.peekedCard(in: vm), row)
        XCTAssertFalse(access.isCurrent(in: vm))
        vm.closePeek()
        XCTAssertNil(StripLayout.peekedCard(in: vm))
    }

    func testRevealedProtectedFullHistoryEditUsesCurrentGrant() async throws {
        let gate = HistoryPanelLockTests.FakeAuthGate(result: true)
        let (vm, controller, row, revision) = try await fixture(protected: true, gate: gate)
        vm.toggleReveal(rowID: row.id)
        await vm.revealTask?.value
        controller.startEdit(id: row.id, revision: revision)
        await controller.operation?.value
        XCTAssertEqual(gate.reasons.count, 1)
        XCTAssertTrue(controller.draft?.text == "Synthetic editor input")
        vm.toggleReveal(rowID: row.id)
        controller.reconcile()
        XCTAssertFalse(controller.isEditing)
        XCTAssertNil(controller.draft)
    }

    func testFilterAndLayoutChangesWaitForOpenDraftAndLeaveProtectionLive() async throws {
        for peek in [false, true] {
            let (vm, controller, row, revision) = try await fixture(pane: false)
            vm.settings.peekOnClick = peek
            vm.displayMode = .strip
            controller.startEdit(id: row.id, revision: revision)
            await controller.operation?.value
            controller.reconcile()
            XCTAssertEqual(vm.displayMode, .strip)
            XCTAssertEqual(vm.peekedID, row.id)
            controller.replaceDraft("Unfinished")
            var new = vm.settings
            new.allowMultipleFilterMatches.toggle()
            new.activitySelections.filters = "video"
            new.quickStripMode = true
            new.previewPaneEnabled = true
            new.stripAutomaticPeek = true
            new.idleLockSeconds = 600
            controller.applyPanelSettings(new, to: vm)
            controller.reconcile()
            XCTAssertTrue(controller.hasUnsavedChanges)
            XCTAssertEqual(controller.draft?.text, "Unfinished")
            XCTAssertEqual(vm.settings.idleLockSeconds, 600)
            XCTAssertTrue(vm.settings.stripPasteOnClick, "Changing the strip's click choice would close the Peek")
            XCTAssertFalse(vm.settings.stripAutomaticPeek)
            XCTAssertEqual(vm.displayMode, .strip)
            XCTAssertEqual(vm.peekedID, row.id)
            XCTAssertFalse(controller.requestClose())
            XCTAssertTrue(controller.confirmDiscard)
            controller.dismiss()
            XCTAssertNil(controller.draft)
            XCTAssertEqual(vm.settings, new)
            XCTAssertEqual(vm.displayMode, .strip)
        }
    }

    func testDraftCanLoadWhileHistoryRefreshReplacesTheDisplayedDetail() async throws {
        let (vm, controller, row, revision) = try await fixture()
        controller.startEdit(id: row.id, revision: revision)
        await vm.reload()
        await controller.operation?.value
        XCTAssertEqual(controller.draft?.text, "Synthetic editor input")
        XCTAssertNil(controller.issue)
        XCTAssertFalse(controller.canSave)
        let stale = await vm.editingText(for: row.id, revision: UUID())
        XCTAssertNil(stale)
        vm.isMaskedForRecording = true
        let masked = await vm.editingText(for: row.id, revision: revision)
        XCTAssertNil(masked)
        vm.setLocked(true)
        let locked = await vm.editingText(for: row.id, revision: revision)
        XCTAssertNil(locked)
    }

    func testFailedSaveKeepsDraftAndRetryClearsUndoWithoutPasting() async throws {
        let (vm, controller, row, revision) = try await fixture(pane: false)
        var attempts = 0
        controller.saveText = { current, value in
            attempts += 1
            XCTAssertEqual(current.id, row.id)
            XCTAssertEqual(current.revision, revision)
            XCTAssertTrue(value.utf8.elementsEqual("Revised".utf8))
            return attempts == 2
        }
        controller.startEdit(id: row.id, revision: revision)
        await controller.operation?.value
        XCTAssertEqual(vm.peekedID, row.id)
        XCTAssertFalse(controller.canSave)
        controller.replaceDraft("Revised")
        XCTAssertTrue(controller.canSave)
        XCTAssertFalse(controller.requestClose())
        XCTAssertTrue(controller.confirmDiscard)
        controller.confirmDiscard = false
        controller.save()
        controller.save()
        await controller.operation?.value
        XCTAssertEqual(attempts, 1)
        XCTAssertTrue(controller.hasUnsavedChanges)
        XCTAssertNotNil(controller.issue)
        XCTAssertTrue(controller.canUndo)
        controller.undo()
        XCTAssertFalse(controller.hasUnsavedChanges)
        controller.redo()
        controller.save()
        await controller.operation?.value
        XCTAssertEqual(attempts, 2)
        XCTAssertFalse(controller.isEditing)
        XCTAssertNil(controller.draft)
        XCTAssertFalse(controller.canUndo)
        XCTAssertFalse(controller.canRedo)
    }

    func testDismissDuringSaveRejectsLateCompletion() async throws {
        let (vm, controller, row, revision) = try await fixture()
        controller.startEdit(id: row.id, revision: revision)
        await controller.operation?.value
        controller.replaceDraft("Revised")
        let reply = AsyncStream<Bool>.makeStream()
        var started = false
        controller.saveText = { _, _ in
            started = true
            for await result in reply.stream { return result }
            return false
        }
        controller.save()
        let task = controller.operation
        for _ in 0..<100 where !started { await Task.yield() }
        XCTAssertTrue(started)
        vm.panelDidHide()
        controller.reconcile()
        reply.continuation.yield(false)
        reply.continuation.finish()
        await task?.value
        XCTAssertFalse(controller.isSaving)
        XCTAssertNil(controller.draft)
        XCTAssertNil(controller.issue)
    }

    func testWrongRevisionLockedAndCoveredRowsRejectEditing() async throws {
        let (vm, controller, row, revision) = try await fixture()
        controller.startEdit(id: row.id, revision: UUID())
        XCTAssertFalse(controller.isEditing)
        controller.startEdit(id: row.id, revision: revision)
        await controller.operation?.value
        XCTAssertTrue(controller.isEditing)
        controller.replaceDraft("Local")
        vm.setLocked(true)
        controller.reconcile()
        XCTAssertNil(controller.draft)
        XCTAssertFalse(controller.canUndo)
        controller.startEdit(id: row.id, revision: revision)
        XCTAssertFalse(controller.isEditing)
        let (secretVM, other, secret, version) = try await fixture(protected: true)
        XCTAssertFalse(secretVM.isRevealed(secret.id))
        other.startEdit(id: secret.id, revision: version)
        XCTAssertFalse(other.isEditing)
    }

    func testChangedRevisionRejectsSaveAndDropsDraft() async throws {
        let (vm, controller, row, revision) = try await fixture()
        controller.saveText = { _, _ in XCTFail("Stale save"); return false }
        controller.startEdit(id: row.id, revision: revision)
        await controller.operation?.value
        controller.replaceDraft("Revised")
        XCTAssertTrue(controller.canSave)
        vm.rows = [HistoryRow(id: row.id, primaryType: .text, sourceBundleID: nil, sourceAppName: nil,
                              capturedAt: row.capturedAt, expiresAt: nil, pinned: false, redacted: false,
                              byteSize: 0, preview: "", labels: [], hasPlainText: true, revision: UUID())]
        XCTAssertFalse(controller.canSave)
        controller.save()
        controller.reconcile()
        XCTAssertNil(controller.draft)
        XCTAssertFalse(controller.isEditing)
    }

    func testMaskAndSelectionChangeInvalidateLocalDrafts() async throws {
        for mask in [true, false] {
            let (vm, controller, row, revision) = try await fixture()
            controller.startEdit(id: row.id, revision: revision)
            await controller.operation?.value
            controller.replaceDraft("Revised")
            XCTAssertTrue(controller.hasUnsavedChanges)
            if mask { vm.isMaskedForRecording = true } else { vm.selectedID = nil }
            controller.reconcile()
            XCTAssertFalse(controller.isEditing)
            XCTAssertNil(controller.document)
            XCTAssertNil(controller.draft)
        }
    }

    func testCustomExpirationUsesCalendarUnitsAndRejectsStaleSelection() async throws {
        let (vm, controller, row, _) = try await fixture()
        var received: [TTLOption] = []
        controller.onExpiration = { id, option in
            XCTAssertEqual(id, row.id)
            received.append(option)
        }
        let options: [TTLOption] = [.minutes(7), .hours(7), .days(7), .weeks(7), .months(7)]
        for option in options {
            controller.chooseExpiration(for: row)
            let target = try XCTUnwrap(controller.expirationTarget)
            controller.applyExpiration(option, to: target)
            controller.applyExpiration(option, to: target)
        }
        controller.chooseExpiration(for: row)
        let stale = try XCTUnwrap(controller.expirationTarget)
        vm.selectedID = nil
        controller.applyExpiration(.months(1), to: stale)
        XCTAssertEqual(received, options)
    }

    func testUndoAndRedoRemainLocalAndCompareUTF8Exactly() {
        var draft = PreviewDraft("é")
        draft.replace(with: "e\u{301}")
        XCTAssertTrue(draft.changed)
        draft.undo()
        XCTAssertFalse(draft.changed)
        draft.redo()
        XCTAssertTrue(draft.changed)
        draft.undo()
        draft.replace(with: "Replacement")
        XCTAssertFalse(draft.canRedo)
        XCTAssertFalse(PreviewDraft("Unrelated").canUndo)
    }

    func testValidationDistinguishesStoredTextFileLinkAndColor() {
        XCTAssertNotNil(PreviewDraft(" ").problem(for: .text, file: false, limit: 5))
        XCTAssertNil(PreviewDraft("").problem(for: .file, file: true, limit: 5))
        XCTAssertNotNil(PreviewDraft("ééé").problem(for: .text, file: false, limit: 5))
        XCTAssertNil(PreviewDraft("https://example.invalid").problem(for: .link, file: false, limit: 100))
        XCTAssertNotNil(PreviewDraft("file:///").problem(for: .link, file: false, limit: 100))
        XCTAssertNil(PreviewDraft("#123456").problem(for: .color, file: false, limit: 100))
        XCTAssertNotNil(PreviewDraft("bad color").problem(for: .color, file: false, limit: 100))
    }

    func testEditorShortcutsKeepReturnAndSpaceForTyping() {
        for modifier in [NSEvent.ModifierFlags.control, .command] {
            XCTAssertEqual(EditorCommand.resolve(key: 6, characters: "z", modifiers: modifier), .undo)
            XCTAssertEqual(EditorCommand.resolve(key: 6, characters: "Z", modifiers: [modifier, .shift]), .redo)
        }
        XCTAssertEqual(EditorCommand.resolve(key: 1, characters: "s", modifiers: .command), .save)
        XCTAssertEqual(EditorCommand.resolve(key: 53, characters: nil, modifiers: []), .cancel)
        XCTAssertNil(EditorCommand.resolve(key: 36, characters: nil, modifiers: []))
        XCTAssertNil(EditorCommand.resolve(key: 49, characters: " ", modifiers: []))
        XCTAssertNil(EditorCommand.resolve(key: 6, characters: "z", modifiers: [.command, .option]))
    }
}
#endif
