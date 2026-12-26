// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import XCTest
import SwiftUI
import Combine
import GRDB
import CryptoKit
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class MenuBarPopoverModelTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_750_000_000)

    // MARK: - Row factory (mirrors HistoryPanelLockTests.makeRow)

    private func makeRow(
        id: UUID = UUID(),
        primaryType: PrimaryType = .text,
        pinned: Bool = false,
        redacted: Bool = false,
        preview: String = "hello world",
        charCount: Int? = nil,
        maskHead: String? = nil,
        maskTail: String? = nil,
        revision: UUID? = nil
    ) -> HistoryRow {
        HistoryRow(
            id: id, primaryType: primaryType, sourceBundleID: nil, sourceAppName: nil,
            capturedAt: base, expiresAt: nil, pinned: pinned, redacted: redacted,
            byteSize: 0, preview: preview, labels: [], charCount: charCount,
            maskHead: maskHead, maskTail: maskTail, revision: revision
        )
    }

    /// The masking decision the popover makes for its current model, byte-identical to
    /// `MenuBarPopoverContent.clipPreview` (feature-17 R7: the popover now follows the panel's
    /// mask rules, fragments included -- fed from the model's own `secretMaskStyle`, not a
    /// hard-coded nil).
    private func display(for model: MenuBarPopoverModel) -> RowDisplayText? {
        guard let row = model.recentClips.first else { return nil }
        return maskedDisplay(
            for: row, isMasked: model.isMaskedForRecording,
            fragments: SecretMaskPolicy.renderFragments(
                style: model.secretMaskStyle, head: row.maskHead, tail: row.maskTail, charCount: row.charCount
            )
        )
    }

    /// The masking decision the popover makes for EVERY recent row, in order. The `ForEach`
    /// in `clipPreview` runs `maskedDisplay` per row, so this mirrors the whole list, not just
    /// the head row -- a secret at any position must mask.
    private func displays(for model: MenuBarPopoverModel) -> [RowDisplayText] {
        model.recentClips.map { row in
            maskedDisplay(
                for: row, isMasked: model.isMaskedForRecording,
                fragments: SecretMaskPolicy.renderFragments(
                    style: model.secretMaskStyle, head: row.maskHead, tail: row.maskTail, charCount: row.charCount
                )
            )
        }
    }

    // MARK: - Last-clip masking (the shared gate, no fork)

    // 1. A plain text last clip shows its preview (the popover renders content for a
    // non-secret, exactly like a row).
    func testNavigationCommitsBeforeAsyncRefreshAndClearsPriorReveal() throws {
        let first = makeRow(revision: UUID())
        let second = makeRow(revision: UUID())
        var model = MenuBarPopoverModel(recentClips: [first, second], selectedClipID: first.id,
                                        revealedClipID: first.id, revealedText: "fixture")
        XCTAssertFalse(model.selectClip(second.id, revision: UUID(), at: base))
        XCTAssertEqual(model.selectedClipID, first.id)
        XCTAssertTrue(model.selectClip(second.id, revision: try XCTUnwrap(second.revision), at: base))
        XCTAssertEqual(model.selectedClipID, second.id)
        XCTAssertEqual(model.shortcutTarget(index: nil)?.id, second.id)
        XCTAssertNil(model.revealedClipID)
        XCTAssertNil(model.revealedText)
        XCTAssertTrue(model.selectClip(first.id, revision: try XCTUnwrap(first.revision), at: base))
        XCTAssertEqual(model.selectedClipID, first.id)
    }

    func testTextLastClipShowsPreview() {
        let model = MenuBarPopoverModel(recentClips: [makeRow(preview: "a copied note")])
        XCTAssertEqual(display(for: model), .text("a copied note"),
                       "a plain last clip renders its preview text")
    }

    // 2. A credential last clip is masked: the popover never shows a secret's plaintext,
    // the same gate as a panel row (a credential's preview is already empty, so the gate
    // masks it regardless).
    func testCredentialLastClipIsMasked() {
        let model = MenuBarPopoverModel(recentClips: [makeRow(primaryType: .credential, preview: "")])
        guard case .masked = display(for: model) else {
            return XCTFail("a credential last clip must mask, never show plaintext")
        }
    }

    // 2b. A redacted last clip masks too (the storeMasked / synced-row shape), through the
    // same gate.
    func testRedactedLastClipIsMasked() {
        let model = MenuBarPopoverModel(recentClips: [makeRow(redacted: true, preview: "")])
        guard case .masked = display(for: model) else {
            return XCTFail("a redacted last clip must mask")
        }
    }

    // 2f. Default settings (hideAll) still render the flat default-16, matching
    // the pre-revision behavior for a user who never opts in.
    func testCredentialLastClipDefaultSettingsStillRendersFlatSixteen() {
        let model = MenuBarPopoverModel(recentClips: [
            makeRow(primaryType: .credential, preview: "", charCount: 6, maskHead: nil, maskTail: "abc")
        ])
        guard case .masked(let spec) = display(for: model) else {
            return XCTFail("a credential last clip must mask")
        }
        XCTAssertEqual(spec, MaskSpec(bulletCount: 16, head: nil, tail: nil),
                       "hideAll (the default) ignores stored fragments/charCount entirely")
    }

    // 2g. Recording beats fragments: the constant 12, no fragments, matching the panel.
    func testRecordingRendersConstantTwelveIgnoringFragments() {
        let row = makeRow(primaryType: .credential, preview: "", charCount: 16, maskHead: "1234", maskTail: "3456")
        let model = MenuBarPopoverModel(
            recentClips: [row], isMaskedForRecording: true, secretMaskStyle: .showEnds
        )
        guard case .masked(let spec) = display(for: model) else {
            return XCTFail("a credential last clip must mask")
        }
        XCTAssertEqual(spec, MaskSpec(bulletCount: 12, head: nil, tail: nil),
                       "recording ignores fragments entirely, same as the panel")
    }

    // 2c. A credential anywhere in the list masks, not just the head row: the popover renders
    // each recent clip through the same per-row gate, so a secret at position 2 is masked while
    // the plain rows around it still show their preview.
    func testCredentialMasksAtAnyPositionInList() {
        let model = MenuBarPopoverModel(recentClips: [
            makeRow(preview: "first note"),
            makeRow(primaryType: .credential, preview: ""),
            makeRow(preview: "third note")
        ])
        let shown = displays(for: model)
        XCTAssertEqual(shown.count, 3)
        XCTAssertEqual(shown[0], .text("first note"), "a plain row before the secret still shows its preview")
        guard case .masked = shown[1] else {
            return XCTFail("a credential at position 2 must mask, never show plaintext")
        }
        XCTAssertEqual(shown[2], .text("third note"), "a plain row after the secret still shows its preview")
    }

    // 3. A live recording masks EVERY last clip, even a plain one: the menu-bar surface
    // hides on-air exactly like the panel (`isMaskedForRecording` flows into the gate).
    func testRecordingMasksEveryLastClip() {
        let model = MenuBarPopoverModel(
            recentClips: [makeRow(preview: "ordinary text")],
            isMaskedForRecording: true
        )
        guard case .masked = display(for: model) else {
            return XCTFail("a live recording must mask the menu-bar last clip too")
        }
    }

    // 4. Empty history / fresh launch: lastClip == nil hides the last-clip block (the
    // popover shows only the quick row + commands; `if let row = model.lastClip` gates it).
    func testEmptyHistoryHidesLastClipBlock() {
        let model = MenuBarPopoverModel(recentClips: [])
        XCTAssertTrue(model.recentClips.isEmpty, "no recent clips -> the model carries none to render")
        XCTAssertNil(display(for: model), "the recent-clips block is absent when there is no clip")
    }

    // MARK: - Quick-row + header state reflection (live, not stale)

    // 5. The quick row reflects the live paused label: paused -> the Pause control reads
    // "Resume" (the popover is rebuilt from the current `paused` on every open).
    func testQuickRowReflectsPausedLabel() {
        let paused = MenuBarPopoverModel(recentClips: [], paused: true)
        let running = MenuBarPopoverModel(recentClips: [], paused: false)
        XCTAssertTrue(paused.paused, "paused state flows into the model that titles the quick-row button")
        XCTAssertFalse(running.paused)
    }

    // 6. The locked state flows into the model (it drives the icon's lock badge via
    // updateState and any lock affordance in the popover).
    func testLockedStateInModel() {
        let locked = MenuBarPopoverModel(recentClips: [], isLocked: true)
        XCTAssertTrue(locked.isLocked, "isLocked flows into the model the icon reads for its lock badge")
    }

    func testCountsUseSingularForOneItem() {
        XCTAssertEqual(itemCountLabel(MenuBarPopoverModel(itemCount: 1).itemCount), "1 item")
        XCTAssertEqual(itemCountLabel(0), "0 items")
        XCTAssertEqual(itemCountLabel(42), "42 items")
    }

    /// `awaitingSetup` is the last initializer argument, so build every state here.
    private func stateModel(
        clips: [HistoryRow] = [], masked: Bool = false, paused: Bool = false, isLocked: Bool = false,
        historyFull: Bool = false, reminder: SetupReminder? = nil, menuOnlyLock: Bool = false,
        awaitingSetup: Bool = false
    ) -> MenuBarPopoverModel {
        MenuBarPopoverModel(recentClips: clips, isMaskedForRecording: masked, paused: paused,
                            isLocked: isLocked, itemCount: 12, historyFull: historyFull,
                            setupReminder: reminder, menuOnlyLock: menuOnlyLock, awaitingSetup: awaitingSetup)
    }

    func testQuickActionReadsPauseOrResume() {
        XCTAssertEqual(stateModel().captureTitle, "Pause")
        XCTAssertEqual(stateModel(paused: true).captureTitle, "Resume")
    }

    func testThePauseAlertShowsUntilResumeAndNeverOverALock() {
        XCTAssertTrue(stateModel(paused: true).showsPauseAlert)
        XCTAssertFalse(stateModel().showsPauseAlert)
        // Other alerts and masking leave it in place.
        XCTAssertTrue(stateModel(masked: true, paused: true, historyFull: true, reminder: .unfinished,
                                 awaitingSetup: true).showsPauseAlert)
        XCTAssertTrue(MenuBarPopoverModel(recentClips: [makeRow()], paused: true, menuRecentItemCount: 0).showsPauseAlert)
        for menuOnly in [false, true] {
            XCTAssertFalse(stateModel(paused: true, isLocked: true, menuOnlyLock: menuOnly).showsPauseAlert)
        }
    }

    func testMaskNoteSaysHowToRevealOrWhyMaskingIsOn() {
        for (masked, recording, note) in [
            (true, false, "Use the eye to reveal one item."),
            (true, true, "Applies to this recording."),
            (false, false, "Records are visible on screen."),
            (false, true, "Records are visible on screen."),
        ] {
            let model = MenuBarPopoverModel(isRecordingDetected: recording, maskRecords: masked)
            XCTAssertEqual(model.maskNote, note, "masked \(masked), recording \(recording)")
        }
        XCTAssertNil(MenuBarPopoverModel(isRecordingDetected: true).maskNote)
    }

    func testStatusReportsTheHighestRankedState() {
        // Each model also sets every lower-ranked flag, so a wrong order shows the wrong label.
        let ranked: [(String, MenuBarPopoverModel)] = [
            ("Menu previews locked", stateModel(masked: true, paused: true, isLocked: true, historyFull: true,
                                                menuOnlyLock: true, awaitingSetup: true)),
            ("Locked", stateModel(masked: true, paused: true, isLocked: true, historyFull: true,
                                  awaitingSetup: true)),
            ("Setup not finished", stateModel(masked: true, paused: true, historyFull: true, awaitingSetup: true)),
            ("History full", stateModel(masked: true, paused: true, historyFull: true)),
            ("Masked", stateModel(masked: true, paused: true)),
            ("Paused", stateModel(paused: true)),
            ("12 items", stateModel())
        ]
        for (expected, model) in ranked { XCTAssertEqual(model.status, expected) }
    }

    func testWaitingForSetupOrPausedStillListsRecentRows() throws {
        let revision = UUID()
        let row = makeRow(revision: revision)
        for (awaitingSetup, paused) in [(true, false), (false, true), (true, true)] {
            var model = stateModel(clips: [row], paused: paused, awaitingSetup: awaitingSetup)
            XCTAssertEqual(model.visibleRows.map(\.id), [row.id])
            XCTAssertEqual(recentBlockState(for: model), .clips([row]))
            XCTAssertEqual(model.captureTitle, paused ? "Resume" : "Pause")
            XCTAssertNotNil(model.mediaSwitchAction(enabled: !model.screenshotCaptureEnabled))
            XCTAssertTrue(model.selectClip(row.id, revision: revision, at: base))
        }
    }

    func testSetupReminderHidesWhileLockedAndOnlyASkippedOneCanBeDismissed() {
        let cases: [(reminder: SetupReminder?, shows: Bool, dismissable: Bool)] = [
            (nil, false, false), (.unfinished, true, false), (.skipped, true, true)
        ]
        for item in cases {
            let model = stateModel(reminder: item.reminder)
            XCTAssertEqual(model.showsSetupReminder, item.shows)
            XCTAssertEqual(model.canDismissSetup, item.dismissable)
            let locked = stateModel(isLocked: true, reminder: item.reminder)
            XCTAssertFalse(locked.showsSetupReminder)
            XCTAssertFalse(locked.canDismissSetup)
        }
    }

    func testLockExplanationDistinguishesTheMenuOnlyLock() {
        XCTAssertEqual(stateModel(isLocked: true).lockExplanation, "Nothing is saved while locked.")
        XCTAssertEqual(stateModel(isLocked: true, menuOnlyLock: true).lockExplanation,
                       "Open History to authenticate and view saved items.")
    }

    // MARK: - ui-18: the popover Inbox slice

    func testShortPopoverListsUseTheirContentHeight() {
        func height(_ count: Int, notice: Bool = false) -> CGFloat {
            let model = MenuBarPopoverModel(
                recentClips: (0..<count).map { _ in makeRow() },
                inbox: notice ? [NoticeEntry(notice: .screenRecordingNeeded())] : []
            )
            let content = MenuBarPopoverContent(model: model, onAction: { _ in })
            return NSHostingView(rootView: content).fittingSize.height
        }
        let one = height(1)
        let five = height(5)
        XCTAssertGreaterThan(five, one)
        // The restored two-line list uses 47 points per row. Extra records scroll in the same viewport.
        XCTAssertEqual(five - one, 4 * 47, accuracy: 1)
        XCTAssertEqual(height(15), five, accuracy: 1)
        XCTAssertEqual(height(25), five, accuracy: 1)
        XCTAssertLessThan(height(0, notice: true) - height(0), 250)
        XCTAssertLessThanOrEqual(height(25) - height(0), 300)
    }

    func testNoticeAndRecentListHeightIsBoundedIndependentlyOfCommands() {
        let clips = (0..<25).map { _ in makeRow(preview: String(repeating: "sample ", count: 40)) }
        let entries = [NoticeEntry(notice: .captureFailed(reason: .unreadable))]
        let model = MenuBarPopoverModel(recentClips: clips, inbox: entries)
        let full = MenuBarPopoverContent(model: model, onAction: { _ in })
        let one = MenuBarPopoverContent(model: MenuBarPopoverModel(recentClips: [makeRow()]), onAction: { _ in })
        XCTAssertEqual(model.recentClips.count, 25)
        let compactHeight = NSHostingView(rootView: one).fittingSize.height
        let fullHeight = NSHostingView(rootView: full).fittingSize.height
        XCTAssertLessThan(compactHeight, fullHeight)
        XCTAssertLessThanOrEqual(fullHeight - compactHeight, 280)
    }

    func testPopoverKeepsActiveAndSnoozedCardsButOmitsClosedCards() {
        let active = NoticeEntry(notice: .oversizedImage(limitBytes: 10 * 1024 * 1024), state: .active)
        let snoozed = NoticeEntry(notice: .captureFailed(reason: .unreadable), state: .snoozed)
        let closed = NoticeEntry(
            notice: .watchedFolderAccessLost(folderID: UUID(), folderDisplayName: "A"), state: .closed)
        let model = MenuBarPopoverModel(recentClips: [], inbox: [active, snoozed, closed])

        XCTAssertEqual(model.inbox, [active, snoozed])
    }

    // 14. A click->popover sets the focused id, carried into the model so the inbox can scroll to and
    // highlight that entry on appear (opening changes no lifecycle state, which is Core-tested).
    func testPopoverModelCarriesFocusedID() {
        let entry = NoticeEntry(notice: .oversizedImage(limitBytes: 10 * 1024 * 1024), state: .active)
        let model = MenuBarPopoverModel(recentClips: [], inbox: [entry], focusedNoticeID: entry.id)
        XCTAssertEqual(model.focusedNoticeID, entry.id,
                       "the focus id is carried so the inbox scrolls/highlights the clicked notice")
    }

    // The empty Inbox carries no entries, so the popover hides the notice block entirely.
    func testEmptyInboxHidesNoticeBlock() {
        let model = MenuBarPopoverModel(recentClips: [])
        XCTAssertTrue(model.inbox.isEmpty, "no notices -> the popover renders no inbox block")
        XCTAssertNil(model.focusedNoticeID)
    }

    // MARK: - One-tap Paste routing (the shipped gated funnel)

    /// The gate spy from HistoryPanelLockTests: a scripted result + the recorded reasons,
    /// so a test asserts both the count and that the credential reason fired.
    final class FakeAuthGate: AuthGating, @unchecked Sendable {
        var result: Bool
        private(set) var reasons: [String] = []
        init(result: Bool) { self.result = result }
        func authenticate(reason: String) async -> Bool {
            reasons.append(reason)
            return result
        }
    }

    private func makeVM(
        gate: AuthGating?,
        requireForCredentials: Bool = true,
        onPaste: @escaping (UUID, Bool) -> Void = { _, _ in }
    ) throws -> (vm: HistoryPanelViewModel, store: ClipStore, crypto: CryptoBox) {
        var settings = AppSettings.default
        settings.requireTouchIDForCredentials = requireForCredentials
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let query = HistoryQuery(dbQueue: store.dbQueue, crypto: crypto)
        let vm = HistoryPanelViewModel(
            query: query,
            settings: settings,
            now: { self.base },
            authGate: gate,
            onPaste: { id, asPlain, _ in onPaste(id, asPlain) }
        )
        return (vm, store, crypto)
    }

    @discardableResult
    private func insertCredential(_ text: String, into store: ClipStore, crypto: CryptoBox) async throws -> UUID {
        let bytes = Data(text.utf8)
        let item = ClipItem(
            contentRefs: [ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
            primaryType: .credential,
            byteSize: bytes.count,
            contentHash: Data((0..<32).map { _ in UInt8.random(in: .min ... .max) }),
            encryption: EncryptionMetadata(keyID: crypto.keyID)
        )
        try await store.insert(item)
        return item.id
    }

    // 8. A credential last clip's one-tap Paste consults the gate and fires onPaste only
    // after a PASSING auth (the popover cannot leak a credential without Touch ID). This is
    // the same funnel `pasteLastClip()` drives.
    #if COPYFROST_AUTO_PASTE
    func testOneTapPasteCredentialGatePassFires() async throws {
        let gate = FakeAuthGate(result: true)
        var pasted: [(UUID, Bool)] = []
        let (vm, store, crypto) = try makeVM(gate: gate, onPaste: { pasted.append(($0, $1)) })
        let id = try await insertCredential("ghp_pastelastclip00000000000000000000", into: store, crypto: crypto)
        vm.settings.autoPasteEnabled = true
        vm.markNeverOpened()
        XCTAssertTrue(vm.rows.isEmpty)
        await vm.pasteFromPopover(id: id)
        XCTAssertTrue(vm.rows.isEmpty)

        XCTAssertEqual(pasted.map(\.0), [id], "the last clip pastes once, only after the gate passes")
        XCTAssertEqual(gate.reasons, ["paste a stored credential"], "the credential paste consulted the gate")
    }
    #endif

    // 9. A credential last clip's one-tap Paste with a FAILING gate never reaches onPaste:
    // a denied Touch ID means the popover delivers nothing.
    func testOneTapPasteCredentialGateFailDoesNotFire() async throws {
        let gate = FakeAuthGate(result: false)
        var pasted = false
        let (vm, store, crypto) = try makeVM(gate: gate, onPaste: { _, _ in pasted = true })
        let id = try await insertCredential("ghp_neverpastes000000000000000000000000", into: store, crypto: crypto)
        vm.markNeverOpened()
        XCTAssertTrue(vm.rows.isEmpty)
        await vm.pasteFromPopover(id: id)
        XCTAssertTrue(vm.rows.isEmpty)

        XCTAssertFalse(pasted, "a failed gate blocks the one-tap Paste: no leak")
        XCTAssertEqual(gate.reasons.count, 1, "the gate was consulted once before any paste")
    }

    // 10. A credential last clip's one-tap Paste with a NIL gate fails closed: nothing
    // pastes (the popover can never deliver a secret without a working gate).
    func testOneTapPasteCredentialNilGateFailsClosed() async throws {
        var pasted = false
        let (vm, store, crypto) = try makeVM(gate: nil, onPaste: { _, _ in pasted = true })
        let id = try await insertCredential("ghp_nilgatefailsclosed00000000000000", into: store, crypto: crypto)
        vm.markNeverOpened()
        XCTAssertTrue(vm.rows.isEmpty)
        await vm.pasteFromPopover(id: id)
        XCTAssertTrue(vm.rows.isEmpty)

        XCTAssertFalse(pasted, "a nil gate fails closed for a credential one-tap Paste")
    }

    // 11. A plain (non-secret) last clip pastes unprompted: the gate is only for secrets,
    // so the common case keeps today's instant behavior.
    func testOneTapPastePlainClipUnprompted() async throws {
        let gate = FakeAuthGate(result: true)
        var pasted: [(UUID, Bool)] = []
        let (vm, store, crypto) = try makeVM(gate: gate, onPaste: { pasted.append(($0, $1)) })
        let bytes = Data("ordinary".utf8)
        let item = ClipItem(
            contentRefs: [ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
            primaryType: .text,
            byteSize: bytes.count,
            contentHash: Data((0..<32).map { _ in UInt8.random(in: .min ... .max) }),
            encryption: EncryptionMetadata(keyID: crypto.keyID)
        )
        try await store.insert(item)
        vm.markNeverOpened()
        XCTAssertTrue(vm.rows.isEmpty)
        await vm.pasteFromPopover(id: item.id)
        XCTAssertTrue(vm.rows.isEmpty)

        XCTAssertNil(vm.pasteGateTask, "a non-secret last clip spawns no gate task")
        XCTAssertEqual(pasted.map(\.0), [item.id], "a plain last clip pastes without prompting")
        XCTAssertTrue(gate.reasons.isEmpty, "no prompt for a non-secret last clip")
    }

    // 12. A row revealed this session pastes without a second prompt: the seconds-old grant
    // covers the one-tap Paste, so a credential the user already unlocked in the panel pastes
    // from the popover without re-prompting (the panel VM is the single source of truth the
    // popover's paste drives through the app).
    func testOneTapPasteRevealedCredentialNoSecondPrompt() async throws {
        let gate = FakeAuthGate(result: true)
        var pasted = false
        let (vm, store, crypto) = try makeVM(gate: gate, onPaste: { _, _ in pasted = true })
        let id = try await insertCredential("ghp_revealthenpastelastclip0000000000", into: store, crypto: crypto)
        await vm.reload()

        vm.toggleReveal(rowID: id)
        await vm.revealTask?.value
        XCTAssertEqual(gate.reasons.count, 1, "precondition: revealing prompted once")

        await vm.pasteFromPopover(id: id)

        XCTAssertNil(vm.pasteGateTask, "a revealed row needs no second gate for the one-tap Paste")
        XCTAssertTrue(pasted, "the revealed grant lets the one-tap Paste fire")
        XCTAssertEqual(gate.reasons.count, 1, "still one prompt total: the reveal covered the paste")
    }

    func testImageSwitchDistinguishesBothSources() {
        for images in [false, true] {
            for folders in [false, true] {
                let model = MenuBarPopoverModel(captureClipboardImages: images,
                                                screenshotAutoCaptureEnabled: folders, watchedFolderCount: 1)
                let content = MenuBarPopoverContent(model: model, onAction: { _ in })
                XCTAssertEqual(content.screenshotCaptureBinding.wrappedValue, images || folders)
                let expected: String
                switch (images, folders) {
                case (true, true): expected = "Images · Videos · Image folders"
                case (true, false): expected = "Images · Videos"
                case (false, true): expected = "Image folders"
                case (false, false): expected = "Choose sources in Capture settings"
                }
                XCTAssertEqual(model.imageSettingsSummary, expected)
            }
        }
        let noFolders = MenuBarPopoverModel(screenshotAutoCaptureEnabled: true, watchedFolderCount: 0)
        XCTAssertEqual(noFolders.imageSettingsSummary, "Choose sources in Capture settings")
    }

    func testLegacyMediaChoicesAreVisibleInTheMenu() {
        let video = MenuBarPopoverModel(captureClipboardImages: false, captureVideo: true)
        XCTAssertTrue(video.screenshotCaptureEnabled)
        XCTAssertEqual(video.mediaCaptureLabel, "Capture media")
        XCTAssertEqual(video.imageSettingsSummary, "Videos")
        let images = MenuBarPopoverModel(captureClipboardImages: true, captureVideo: false,
                                         watchFolderVideos: false, screenshotAutoCaptureEnabled: true,
                                         watchedFolderCount: 1)
        XCTAssertEqual(images.mediaCaptureLabel, "Capture media")
        XCTAssertEqual(images.imageSettingsSummary, "Images · Image folders")
        XCTAssertEqual(MenuBarPopoverModel().mediaCaptureLabel, "Capture media")
    }

    // 17. Flipping the switch emits exactly one .toggleScreenshotCapture and nothing else: the
    // popover never writes the setting itself, it routes through AppDelegate's update(settings:) like
    // the quick row, so the watcher reacts live and the change is logged once by the settings observer.
    func testScreenshotSwitchFlipEmitsToggleAction() {
        var actions: [MenuBarController.Action] = []
        let content = MenuBarPopoverContent(
            model: MenuBarPopoverModel(recentClips: [], captureClipboardImages: true),
            onAction: { actions.append($0) })

        content.screenshotCaptureBinding.wrappedValue = false   // the user flips the switch off

        guard actions.count == 1, case .toggleScreenshotCapture = actions[0] else {
            return XCTFail("flipping the switch emits exactly one .toggleScreenshotCapture action")
        }
    }

    // MARK: - Recent menu order

    private func recentIDs(_ rows: [HistoryRow]) -> [UUID] {
        guard case .clips(let visible) = recentBlockState(for: MenuBarPopoverModel(recentClips: rows)) else {
            XCTFail("Expected visible recent clips")
            return []
        }
        return visible.map(\.id)
    }

    func testMenuGroupsPinsWithoutChangingOrderWithinGroups() {
        let unpinned = (0..<5).map { _ in makeRow() }
        let ids = unpinned.map(\.id)
        var rows = unpinned
        rows[1] = makeRow(id: ids[1], pinned: true)
        rows[3] = makeRow(id: ids[3], pinned: true)

        XCTAssertEqual(recentIDs(unpinned), ids)
        XCTAssertEqual(recentIDs(rows), [ids[1], ids[3], ids[0], ids[2], ids[4]])
    }

    func testMenuAppliesFifteenItemCeilingAfterGroupingPins() {
        let regular = (0..<15).map { _ in makeRow() }
        let pin = makeRow(pinned: true)
        let expected = [pin.id] + regular.prefix(14).map(\.id)
        XCTAssertEqual(recentIDs(regular), regular.map(\.id))
        XCTAssertEqual(recentIDs([pin] + regular), expected)
        XCTAssertEqual(recentIDs(regular + [pin]), expected)
    }

    // MARK: - fix-10: the locked recent-clips block (Decision 4)

    // The pure decision `clipPreview` makes for the recent-clips block, mirroring how `display`
    // above mirrors `clipPreview`'s per-row masking. Locked wins over "has clips" -- a locked
    // popover renders ONE placeholder row, never N (masked or not); this is the seam that proves
    // the view's branch ORDER, not just the model's fields.
    private func recentBlockState(for model: MenuBarPopoverModel) -> MenuBarPopoverContent.RecentBlockState {
        MenuBarPopoverContent.recentBlockState(for: model)
    }

    // 18. Locked + empty renders the locked placeholder, not the "no clips yet" hidden state:
    // the two must stay distinguishable (the plan's F1 fix -- a locked popover must say so, not
    // silently look like a fresh, empty history).
    func testLockedEmptyShowsLockedPlaceholderNotHidden() {
        let model = MenuBarPopoverModel(recentClips: [], isLocked: true)
        XCTAssertEqual(recentBlockState(for: model), .locked,
                       "locked + no clips must render the locked placeholder, distinct from hidden")
    }

    // 19. Unlocked + empty stays hidden (today's "no clips yet" behavior, case 4, unchanged).
    func testUnlockedEmptyStaysHidden() {
        let model = MenuBarPopoverModel(recentClips: [], isLocked: false)
        XCTAssertEqual(recentBlockState(for: model), .hidden)
    }

    // 20. Locked wins over "has clips": even if a caller somehow fed non-empty recentClips
    // alongside isLocked (AppDelegate never does -- PopoverLockPolicy zeroes the fetch -- but the
    // VIEW must not trust that), the view must still show the ONE locked placeholder, never the
    // clip list. This is the defense-in-depth precedence the plan calls for.
    func testLockedWithClipsStillShowsLockedPlaceholder() {
        let model = MenuBarPopoverModel(recentClips: [makeRow(preview: "should never render")], isLocked: true)
        XCTAssertEqual(recentBlockState(for: model), .locked,
                       "locked must win over a non-empty recentClips: never N rows while locked")
    }

    // 21. Unlocked + clips renders the clip list (today's normal behavior, unchanged).
    func testUnlockedWithClipsShowsClips() {
        let rows = [makeRow(preview: "a note")]
        let model = MenuBarPopoverModel(recentClips: rows, isLocked: false)
        XCTAssertEqual(recentBlockState(for: model), .clips(rows))
    }

    // 22. The locked placeholder routes to the SAME gate `.openHistory` uses: the popover cannot
    // paste from a locked state, so the only affordance is "go authenticate in the real panel."
    func testLockedPlaceholderActionRoutesToOpenHistory() {
        guard case .openHistory = MenuBarPopoverContent.lockedPlaceholderAction else {
            return XCTFail("the locked placeholder row must route to .openHistory, the real auth gate")
        }
    }

    // MARK: - fix-24: the quick-row Lock/Unlock control

    // 23. Unlocked: the quick-row control reads Lock and dispatches .lockNow -- today's
    // immediate-lock behavior, pinned so it can't regress while fixing the locked side.
    func testLockControlUnlockedReadsLockAndLocksImmediately() {
        let spec = MenuBarPopoverContent.lockControlSpec(
            for: MenuBarPopoverModel(recentClips: [], isLocked: false))
        XCTAssertEqual(spec.title, "Lock")
        XCTAssertEqual(spec.systemImage, "lock")
        guard case .lockNow = spec.action else {
            return XCTFail("unlocked control must dispatch .lockNow")
        }
    }

    // 24. Locked: the quick-row control reads Unlock and routes to the SAME .openHistory gate
    // the locked placeholder row uses (fix-10) -- no new popover-local auth path. Opening the
    // panel while locked auto-fires requestUnlock, so this IS the unlock affordance.
    func testLockControlLockedReadsUnlockAndRoutesToOpenHistory() {
        let spec = MenuBarPopoverContent.lockControlSpec(
            for: MenuBarPopoverModel(recentClips: [], isLocked: true))
        XCTAssertEqual(spec.title, "Unlock")
        XCTAssertEqual(spec.systemImage, "lock.open")
        guard case .openHistory = spec.action else {
            return XCTFail("locked control must dispatch .openHistory, the real auth gate")
        }
    }

    // MARK: - fix-25: the popover mask never discloses a secret's real length either
    //
    // The popover follows the same rule as the panel: a masked recent clip renders the constant
    // 16-glyph total, independent of `row.charCount`, on this menu-bar surface too. The durable pin
    // mirrors `clipPreview` minus the (removed) `realSize` argument, so it COMPILES and stays
    // GREEN before and after fix-25.

    /// The popover's per-row mask decision minus the `realSize`/`showRealSecretSize` plumbing fix-25
    /// deletes, so this helper survives the removal unchanged. Fragments are passed CONSTANT to
    /// isolate the length-disclosure question from `renderFragments`' charCount-gated guard.
    private func fix25PopoverMask(_ model: MenuBarPopoverModel, fragments: MaskFragments?) -> RowDisplayText? {
        guard let row = model.recentClips.first else { return nil }
        return maskedDisplay(for: row, isMasked: model.isMaskedForRecording, fragments: fragments)
    }

    // DURABLE (green today AND after fix-25): the popover renders the SAME masked spec for a
    // credential clip whose charCount is 6, 42, or nil -- the constant 16 total, never the length.
    func testFix25PopoverMaskIndependentOfCharCount() {
        let fixed = MaskFragments(head: "1234", tail: "3456")
        let specs: [RowDisplayText?] = [6, 42, nil].map { cc in
            let row = makeRow(primaryType: .credential, preview: "", charCount: cc,
                              maskHead: "1234", maskTail: "3456")
            let model = MenuBarPopoverModel(recentClips: [row], secretMaskStyle: .showEnds)
            return fix25PopoverMask(model, fragments: fixed)
        }
        XCTAssertEqual(specs[0], specs[1], "the popover mask must not vary with charCount (6 vs 42)")
        XCTAssertEqual(specs[1], specs[2], "the popover mask must not vary with charCount (42 vs nil)")
        XCTAssertEqual(specs[0], .masked(MaskSpec(bulletCount: 8, head: "1234", tail: "3456")),
                       "16 - 8 visible = 8 bullets, the constant total")
    }
}
#endif
