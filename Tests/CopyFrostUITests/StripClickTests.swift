// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import CryptoKit
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class StripClickTests: XCTestCase {
    private var pasted: [UUID] = []

    private func model(_ change: (inout AppSettings) -> Void = { _ in }) throws -> HistoryPanelViewModel {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        var settings = AppSettings.default
        change(&settings)
        let vm = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto), settings: settings,
                                       onPaste: { [weak self] id, _, _ in self?.pasted.append(id) })
        vm.displayMode = .strip
        return vm
    }

    private func row(_ type: PrimaryType = .text, missing: Bool = false) -> HistoryRow {
        HistoryRow(id: UUID(), primaryType: type, sourceBundleID: nil, sourceAppName: nil,
                   capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
                   byteSize: 4, preview: "Test", labels: [], hasPlainText: !missing, revision: UUID(),
                   fileAvailability: missing ? .deleted : nil)
    }

    func testStripClickPastesByDefaultWhateverHistoryChooses() throws {
        let vm = try model { $0.pasteOnSelect = false }
        let rows = [row(), row()]
        vm.rows = rows
        XCTAssertEqual(vm.tapAction(), .paste)
        vm.clickStripCard(id: rows[1].id)
        XCTAssertEqual(pasted, [rows[1].id])
        XCTAssertNil(vm.peekedID)
        vm.displayMode = .full
        XCTAssertEqual(vm.tapAction(), .select, "History keeps its own stored choice")
    }

    func testClickOnlySelectsAHiddenSecret() throws {
        let vm = try model()
        let rows = [row(), row(.credential)]
        vm.rows = rows
        XCTAssertTrue(vm.settings.stripPasteOnClick)
        vm.clickStripCard(id: rows[1].id)
        XCTAssertEqual(vm.selectedID, rows[1].id)
        XCTAssertNil(vm.peekedID)
        XCTAssertFalse(vm.isAuthenticating)
        XCTAssertTrue(pasted.isEmpty, "Paste on click never delivers a card that still hides its content")
    }

    func testSelectOnlyStripLeavesHistoryPasteAlone() throws {
        let vm = try model {
            $0.stripPasteOnClick = false
            $0.pasteOnSelect = true
        }
        let rows = [row(), row()]
        vm.rows = rows
        XCTAssertEqual(vm.tapAction(), .select)
        vm.clickStripCard(id: rows[1].id)
        XCTAssertEqual(vm.selectedID, rows[1].id)
        XCTAssertNil(vm.peekedID)
        XCTAssertTrue(pasted.isEmpty)
        vm.moveSelection(by: -1)
        XCTAssertEqual(vm.selectedID, rows[0].id)
        XCTAssertNil(vm.peekedID)
        XCTAssertTrue(pasted.isEmpty, "Arrow keys never deliver")
        vm.displayMode = .full
        XCTAssertEqual(vm.tapAction(), .paste)
    }

    func testAutomaticPeekFollowsClicksAndArrowsWithoutDelivering() throws {
        let vm = try model { $0.stripAutomaticPeek = true }
        XCTAssertFalse(vm.settings.stripPasteOnClick)
        let rows = [row(), row(), row()]
        vm.rows = rows
        vm.clickStripCard(id: rows[0].id)
        XCTAssertEqual(vm.selectedID, rows[0].id)
        XCTAssertEqual(vm.peekedID, rows[0].id)
        vm.moveSelection(by: 1)
        XCTAssertEqual(vm.peekedID, rows[1].id)
        // Space closes it for this card only. The next move opens the next one.
        vm.togglePeek()
        XCTAssertNil(vm.peekedID)
        vm.moveSelection(by: 1)
        XCTAssertEqual(vm.peekedID, rows[2].id)
        vm.clickStripCard(id: rows[2].id)
        XCTAssertEqual(vm.peekedID, rows[2].id, "A second click keeps the open Peek")
        XCTAssertTrue(pasted.isEmpty)
    }

    func testAutomaticPeekSkipsProtectedMissingAndMaskedCards() async throws {
        let vm = try model { $0.stripAutomaticPeek = true }
        let rows = [row(), row(.credential), row(.file, missing: true)]
        XCTAssertTrue(rows[1].isProtected)
        XCTAssertTrue(rows[2].originalUnavailable)
        vm.rows = rows
        vm.clickStripCard(id: rows[0].id)
        XCTAssertEqual(vm.peekedID, rows[0].id)
        vm.moveSelection(by: 1)
        XCTAssertEqual(vm.selectedID, rows[1].id)
        XCTAssertNil(vm.peekedID, "Reaching a protected card closes the open Peek")
        vm.clickStripCard(id: rows[1].id)
        XCTAssertNil(vm.peekedID)
        vm.moveSelection(by: 1)
        XCTAssertEqual(vm.selectedID, rows[2].id)
        XCTAssertNil(vm.peekedID)
        XCTAssertNil(vm.detailTask)

        vm.isMaskedForRecording = true
        // Masking starts its own reload. Wait for a current page before placing the cards again.
        for _ in 0..<20 where !vm.hasCurrentResults { await vm.reload() }
        XCTAssertTrue(vm.hasCurrentResults)
        vm.rows = rows
        vm.clickStripCard(id: rows[0].id)
        XCTAssertEqual(vm.selectedID, rows[0].id)
        XCTAssertNil(vm.peekedID)
        vm.moveSelection(by: 1)
        XCTAssertNil(vm.peekedID)
        XCTAssertTrue(pasted.isEmpty)

        vm.setLocked(true)
        vm.rows = rows
        vm.clickStripCard(id: rows[0].id)
        vm.moveSelection(by: 1)
        XCTAssertNil(vm.peekedID)
    }

    func testTurningAutomaticPeekOffClosesItsPeek() throws {
        let vm = try model { $0.stripAutomaticPeek = true }
        let rows = [row(), row()]
        vm.rows = rows
        vm.clickStripCard(id: rows[0].id)
        XCTAssertEqual(vm.peekedID, rows[0].id)
        vm.settings.stripAutomaticPeek = false
        XCTAssertNil(vm.peekedID)
        XCTAssertNil(vm.detail)
        XCTAssertFalse(vm.settings.stripPasteOnClick, "Turning the active choice off leaves select only")

        vm.settings.stripAutomaticPeek = true
        vm.clickStripCard(id: rows[1].id)
        XCTAssertEqual(vm.peekedID, rows[1].id)
        vm.settings.stripPasteOnClick = true
        XCTAssertFalse(vm.settings.stripAutomaticPeek)
        XCTAssertNil(vm.peekedID)
        vm.clickStripCard(id: rows[0].id)
        XCTAssertEqual(pasted, [rows[0].id])
    }

    func testOptionsMenuTogglesTheStripChoicesAndNothingElse() throws {
        let vm = try model { $0.pasteOnSelect = false }
        let before = vm.settings
        XCTAssertEqual(Array(StripOption.choices.suffix(4)), [.icons, .pasteOnClick, .automaticPeek, .settings])
        XCTAssertEqual(StripOption.automaticPeek.title(pastes: vm.pastes), "Automatic Peek")
        XCTAssertEqual(StripOption.automaticPeek.symbol(pastes: vm.pastes), "eye")
        XCTAssertEqual(StripOption.automaticPeek.identifier, "strip.automaticPeek")
        XCTAssertTrue(StripOption.pasteOnClick.checked(in: vm.settings))
        XCTAssertFalse(StripOption.automaticPeek.checked(in: vm.settings))

        StripOption.automaticPeek.apply(to: vm)
        XCTAssertTrue(StripOption.automaticPeek.checked(in: vm.settings))
        XCTAssertFalse(StripOption.pasteOnClick.checked(in: vm.settings))
        StripOption.automaticPeek.apply(to: vm)
        XCTAssertFalse(vm.settings.stripAutomaticPeek || vm.settings.stripPasteOnClick)
        StripOption.pasteOnClick.apply(to: vm)
        XCTAssertTrue(vm.settings.stripPasteOnClick)
        XCTAssertEqual(vm.settings, before, "History and the status menu keep their own choices")

        vm.displayMode = .full
        StripOption.automaticPeek.apply(to: vm)
        XCTAssertFalse(vm.settings.stripAutomaticPeek, "The menu acts only on a visible strip")
    }

    #if COPYFROST_AUTO_PASTE
    func testSettingsOfferThreeStripChoicesWithALiveHint() {
        var settings = AppSettings.default
        settings.autoPasteEnabled = true
        let controls = { ViewSettingsControls(settings: Binding(get: { settings }, set: { settings = $0 })) }
        let key = "Return"
        XCTAssertEqual(StripClickChoice(settings), .paste)
        XCTAssertEqual(controls().stripClickHint, "Click or press \(key) to paste into the last app. Arrows only select.")

        controls().stripAction.wrappedValue = .peek
        XCTAssertTrue(settings.stripAutomaticPeek)
        XCTAssertFalse(settings.stripPasteOnClick)
        XCTAssertEqual(controls().stripClickHint, "Click or use arrow keys to preview. \(key) pastes into the last app.")

        controls().stripAction.wrappedValue = .select
        XCTAssertFalse(settings.stripAutomaticPeek || settings.stripPasteOnClick)
        XCTAssertEqual(controls().stripClickHint, "Click to select. \(key) pastes into the last app.")

        settings.autoPasteEnabled = false
        XCTAssertEqual(controls().stripClickHint, "Click to select. \(key) copies for ⌘V.")
        XCTAssertEqual(StripClickChoice.allCases.map { $0.title(in: settings, allowed: true) },
                       ["Select only", "Copy on click", "Automatic Peek"])
        controls().stripAction.wrappedValue = .paste
        XCTAssertEqual(controls().stripClickHint, "Click or press \(key) to copy for ⌘V. Arrows only select.")
        settings.stripAutomaticPeek = true
        XCTAssertEqual(StripClickChoice(settings), .peek)
        XCTAssertEqual(controls().stripClickHint, "Click or use arrow keys to preview. \(key) copies for ⌘V.")
        XCTAssertFalse(settings.pasteOnSelect, "History keeps its own choice")
    }
    #endif
}
#endif
