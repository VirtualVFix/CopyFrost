// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import CryptoKit
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

final class SetupLayoutStepTests: XCTestCase {
    private let catalog = GuideFixture.catalog

    func testTheSampleStripFillsItsRowsAndLeavesNoEmptyColumn() {
        for width in [440.0, 480, 540] {
            for rows in 1...4 {
                let area = CGSize(width: width, height: SetupIllustration.stripHeight(rows: rows))
                let fit = SampleStrip.Fit(rows: rows, in: area)
                XCTAssertEqual(fit.rows, rows)
                XCTAssertLessThanOrEqual(fit.size.width, area.width + 0.5)
                XCTAssertLessThanOrEqual(fit.size.height, area.height + 0.5)
                XCTAssertLessThanOrEqual(fit.columns * fit.rows, SampleStrip.examples.count, "Every card needs its own sample")
                let column = (StripLayout.card.width + StripLayout.spacing) * fit.scale
                XCTAssertLessThan(area.width - fit.size.width, column, "Room for a whole column must not stay empty")
            }
        }
        XCTAssertGreaterThan(SampleStrip.Fit(rows: 1, in: CGSize(width: 440, height: SetupIllustration.stripHeight(rows: 1))).scale,
                             SampleStrip.Fit(rows: 2, in: CGSize(width: 440, height: SetupIllustration.stripHeight(rows: 2))).scale)
    }

    @MainActor func testTheHistorySampleShowsFewLargeCards() {
        let area = SampleHistory.stripCanvas
        for (rows, columns) in [(1, 4), (2, 5), (3, 5), (4, 4)] {
            let fit = SampleStripWindow.fitting(rows: rows, in: area)
            let size = SampleStripWindow.size(columns: columns, rows: rows)
            XCTAssertEqual(fit.columns, columns)
            XCTAssertEqual(fit.rows, rows)
            XCTAssertLessThanOrEqual(columns * rows, SampleStrip.examples.count, "Every card needs its own sample")
            XCTAssertEqual(max(size.width * fit.scale / area.width, size.height * fit.scale / area.height), 1, accuracy: 0.001)
        }
    }

    func testStripClickChoicesExcludeEachOtherAndMoveTogether() {
        let start = GuideFixture.snapshot
        XCTAssertTrue(start.settings.stripPasteOnClick)
        var draft = SetupDraft(snapshot: start, catalog: catalog, firstRun: false)
        draft.value.settings.stripAutomaticPeek = true
        XCTAssertFalse(draft.value.settings.stripPasteOnClick)
        var result = draft.finished(over: start, catalog: catalog).settings
        XCTAssertTrue(result.stripAutomaticPeek)
        XCTAssertFalse(result.stripPasteOnClick)
        XCTAssertEqual(result.pasteOnSelect, start.settings.pasteOnSelect, "Full history has its own choice")

        draft.value.settings.stripAutomaticPeek = false
        result = draft.finished(over: start, catalog: catalog).settings
        XCTAssertFalse(result.stripAutomaticPeek || result.stripPasteOnClick, "Both may be off")

        var live = start
        live.settings.stripPasteOnClick = false
        draft.value.settings.stripAutomaticPeek = true
        result = draft.finished(over: live, catalog: catalog).settings
        XCTAssertFalse(result.stripAutomaticPeek, "A change made meanwhile in Settings wins as a pair")
    }

    func testPasteOnClickIsTheChoiceOfTheChosenLayout() {
        for history in [true, false] {
            var value = GuideFixture.snapshot
            value.settings.pasteOnSelect = history
            for (paste, peek) in [(true, false), (false, true), (false, false)] {
                value.settings.stripAutomaticPeek = peek
                value.settings.stripPasteOnClick = paste
                value.layout = .strip
                XCTAssertEqual(value.pasteOnClick, value.settings.stripPasteOnClick)
                XCTAssertEqual(value.pasteOnClick, paste)
                value.layout = .list
                XCTAssertEqual(value.pasteOnClick, history)
            }
        }
        var value = GuideFixture.snapshot
        value.layout = .strip
        value.settings.stripAutomaticPeek = true
        value.pasteOnClick = true
        XCTAssertFalse(value.settings.stripAutomaticPeek, "Pasting and previewing on click exclude each other")
        XCTAssertEqual(value.layout, .strip)
    }

    @MainActor
    func testTurningPasteOnClickOffInSetupLeavesAStripClickThatOnlySelects() throws {
        var start = GuideFixture.snapshot
        start.settings.pasteOnSelect = true
        start.layout = .strip
        var draft = SetupDraft(snapshot: start, catalog: catalog, firstRun: false)
        draft.value.pasteOnClick = false
        let result = draft.finished(over: start, catalog: catalog).appliedSettings
        XCTAssertFalse(result.stripPasteOnClick)
        XCTAssertTrue(result.pasteOnSelect, "History keeps its own choice")

        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        var pasted = 0
        let model = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto), settings: result,
                                          onPaste: { _, _, _ in pasted += 1 })
        model.displayMode = .strip
        model.rows = (0..<2).map { _ in
            HistoryRow(id: UUID(), primaryType: .text, sourceBundleID: nil, sourceAppName: nil, capturedAt: Date(),
                       expiresAt: nil, pinned: false, redacted: false, byteSize: 4, preview: "Test", labels: [],
                       hasPlainText: true, revision: UUID())
        }
        let second = model.rows[1].id
        model.clickStripCard(id: second)
        XCTAssertEqual(model.selectedID, second)
        XCTAssertNil(model.peekedID)
        XCTAssertEqual(pasted, 0)
    }

    func testFinishingWithoutTouchingTheSwitchKeepsBothStripChoices() {
        for (paste, peek) in [(true, false), (false, true), (false, false)] {
            for layout in SetupLayout.allCases {
                var start = GuideFixture.snapshot
                start.layout = layout
                start.settings.stripAutomaticPeek = peek
                start.settings.stripPasteOnClick = paste
                var draft = SetupDraft(snapshot: start, catalog: catalog, firstRun: false)
                SetupStep.allCases.forEach { draft.visit($0) }
                let result = draft.finished(over: start, catalog: catalog).appliedSettings
                XCTAssertEqual(result.stripPasteOnClick, paste)
                XCTAssertEqual(result.stripAutomaticPeek, peek)
                XCTAssertEqual(result.pasteOnSelect, start.settings.pasteOnSelect)
                XCTAssertEqual(result.peekOnClick, start.settings.peekOnClick)
            }
        }
    }

    #if COPYFROST_AUTO_PASTE
    func testTheHintDescribesTheKeysAndTheClickOfTheChosenLayout() {
        var value = GuideFixture.snapshot
        value.layout = .strip
        value.settings.autoPasteEnabled = true
        XCTAssertEqual(value.layoutHint(canPaste: true),
                       "Use the arrow keys to select. Space opens or closes the preview. " +
                       "Click or press Return to paste into the last app. Arrows only select.")
        XCTAssertTrue(value.layoutHint(canPaste: false).hasSuffix("Click or press Return to copy for ⌘V. Arrows only select."))
        value.settings.stripAutomaticPeek = true
        XCTAssertTrue(value.layoutHint(canPaste: true)
            .hasSuffix("Click or use arrow keys to preview. Return pastes into the last app."))
        value.layout = .side
        value.settings.pasteOnSelect = false
        value.settings.autoPasteEnabled = false
        XCTAssertEqual(value.layoutHint(canPaste: true),
                       "Drag the divider to adjust the preview. Click to select. Return copies for ⌘V.")
    }
    #endif

    @MainActor
    func testTheAppearanceNoteSaysWhatMacOSDoes() {
        XCTAssertEqual(SetupPreferences.appearanceNote(.system, dark: true), "Follows macOS. Currently Dark.")
        XCTAssertEqual(SetupPreferences.appearanceNote(.dark, dark: true), "CopyFrost stays Dark when macOS changes.")
        XCTAssertEqual(SetupPreferences.appearanceNote(.light, dark: false), "CopyFrost stays Light when macOS changes.")
    }

    func testAReopenedGuideNamesTheCurrentSetupUntilBasicIsChosen() {
        var start = catalog.snapshot(.default)
        XCTAssertTrue(SetupDraft(snapshot: start, catalog: catalog, firstRun: false).startsFromBasic)
        start.filters = SetupPins(ids: ["link"], custom: ["link"], usesCustom: true)
        var draft = SetupDraft(snapshot: start, catalog: catalog, firstRun: false)
        XCTAssertFalse(draft.startsFromBasic)
        draft.useBasic(catalog)
        XCTAssertTrue(draft.startsFromBasic)
        XCTAssertTrue(draft.canRestore)
    }
}
#endif
