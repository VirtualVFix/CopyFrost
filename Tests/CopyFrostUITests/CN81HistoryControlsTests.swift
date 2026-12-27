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
final class CN81HistoryControlsTests: XCTestCase {
    private func pinnedRow() -> HistoryRow {
        HistoryRow(id: UUID(), primaryType: .text, sourceBundleID: nil, sourceAppName: nil,
                   capturedAt: Date(), expiresAt: nil, pinned: true, redacted: false,
                   byteSize: 4, preview: "Test", labels: [], hasPlainText: true,
                   quickNumber: 7, revision: UUID())
    }

    func testPinKeepsOneTrailingSlotAndItsOriginalDigitAcrossListLayouts() throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let model = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto))
        let row = pinnedRow()
        model.rows = [row]
        let panel = HistoryPanelView(viewModel: model)

        for (pane, peek) in [(true, false), (false, false), (false, true)] {
            var settings = AppSettings.default
            settings.previewPaneEnabled = pane
            settings.peekOnClick = peek
            settings.inlineActions = true
            model.setSettings(settings)
            model.selectedID = nil
            let idle = panel.historyRow(row)
            XCTAssertEqual(idle.quickNumber, 7)
            XCTAssertEqual(idle.visibleActions, [.pin(pinned: true)])
            XCTAssertTrue(idle.reservesDeleteSlot)

            model.select(row.id)
            let selected = panel.historyRow(row)
            XCTAssertEqual(selected.quickNumber, 7)
            XCTAssertEqual(selected.visibleActions.filter { $0.button == .pin }, [.pin(pinned: true)])
            // Only the layout without a side preview ends the buttons with More.
            XCTAssertEqual(Array(selected.visibleActions.suffix(pane ? 2 : 3)),
                           pane ? [.pin(pinned: true), .delete] : [.pin(pinned: true), .delete, .more])
            XCTAssertEqual(idle.reservesMoreSlot, !pane)
            XCTAssertFalse(selected.reservesMoreSlot)
        }
    }

    func testMaskedHistoryOmitsMoreAndItsSlotWhileMenuAndOptInKeepIt() {
        let row = pinnedRow()
        var history = HistoryRowView(row: row, isSelected: true, isMasked: true,
                                     inlineActions: true, recordingMaskEnabled: true)
        let menu = HistoryRowView(row: row, isSelected: true, isMasked: true,
                                  rowButtons: .menu, isMenu: true, recordingMaskEnabled: true)
        let standard: [InlineRowAction] = [.reveal(revealed: false), .paste, .pin(pinned: true)]
        XCTAssertEqual(menu.visibleActions, standard + [.more])
        XCTAssertEqual(history.visibleActions, standard)
        let idle = HistoryRowView(row: row, isSelected: false, isMasked: true,
                                  inlineActions: true, recordingMaskEnabled: true)
        XCTAssertEqual(idle.actionSlots, standard)
        history.rowButtons[.more] = true
        XCTAssertEqual(history.visibleActions, standard + [.more])
    }

    func testMaskedContextActionsRemainReachableWithoutInlineMore() {
        let row = pinnedRow()
        let actions = RowMenuModel.sections(for: row, isLocked: false, isMasked: true)
            .flatMap { $0 }.compactMap(\.action)
        XCTAssertTrue(actions.contains(.togglePin))
        XCTAssertFalse(actions.contains(.editItem))
        XCTAssertTrue(RowMenuModel.sections(for: row, isLocked: true, isMasked: true).isEmpty)
        XCTAssertEqual(PanelKeyCommand.resolve(key: 47, characters: ".", flags: .command,
                                               mode: .full, editing: false, locked: false), .actions)
    }

    func testStripPeekHonorsSelectionEligibilityLockAndCustomBinding() {
        func space(_ mode: PanelDisplayMode, locked: Bool = false, enabled: Bool = true) -> PanelKeyCommand? {
            PanelKeyCommand.resolve(key: 49, characters: " ", flags: [], mode: mode,
                                    editing: false, locked: locked, peekEnabled: enabled)
        }
        XCTAssertEqual(space(.full), .peek)
        XCTAssertNil(space(.strip, locked: true))
        XCTAssertNil(space(.strip, enabled: false))
        XCTAssertEqual(space(.strip), .peek)

        var keys = ShortcutPreferences()
        keys.bindings[.peek] = LocalShortcut(key: "j", modifiers: .command)
        XCTAssertNil(PanelKeyCommand.resolve(key: 49, characters: " ", flags: [], mode: .strip,
                                             editing: false, locked: false, preferences: keys))
        XCTAssertEqual(PanelKeyCommand.resolve(key: 38, characters: "j", flags: .command, mode: .strip,
                                               editing: false, locked: false, preferences: keys), .peek)
    }

    func testOverflowAddsOnlyASliverBeyondTheGapAtEachMultirowLimit() {
        let available = CGSize(width: 800, height: 700)
        func height(limit: Int, count: Int) -> CGFloat {
            StripLayout(limit: limit, itemCount: count).size(fitting: available).height
        }
        let single = height(limit: 1, count: 7)
        XCTAssertEqual(height(limit: 1, count: 8), single)
        for limit in 2...4 {
            let capacity = 7 * limit
            let full = height(limit: limit, count: capacity)
            XCTAssertEqual(height(limit: limit, count: 7), single)
            XCTAssertEqual(full - single, CGFloat(limit - 1) * (114 + 7))
            let sliver = height(limit: limit, count: capacity + 1) - full - 7
            XCTAssertGreaterThan(sliver, 0)
            XCTAssertLessThan(sliver, 114)
            XCTAssertEqual(height(limit: limit, count: capacity + 8), height(limit: limit, count: capacity + 1))
        }
    }

    // The popover and its presentation state are private to the panel.
    func testHistoryLayoutHasNamedOpenAndCloseControls() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let url = root.appendingPathComponent("Sources/CopyFrostUI/Panel/HistoryPanelView.swift")
        let panel = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(panel.contains(#".accessibilityIdentifier("history.viewOptions")"#))
        let labels = panel.split(separator: "\n").filter { $0.contains(".accessibilityLabel(") }
        XCTAssertTrue(labels.contains { $0.contains(#""History layout""#) })
        XCTAssertTrue(labels.contains { $0.contains(#""Close History layout""#) })
    }

    func testRecordPinMatchesTheOriginalTiltedOutline() throws {
        let outline = RecordPinGlyph.Outline().path(in: CGRect(x: 0, y: 0, width: 24, height: 24))
        XCTAssertTrue(outline.contains(CGPoint(x: 12, y: 12)))
        XCTAssertTrue(outline.contains(CGPoint(x: 17, y: 6)))
        XCTAssertFalse(outline.contains(CGPoint(x: 5, y: 5)))
        let tip = try XCTUnwrap(outline.currentPoint)
        XCTAssertEqual(tip.x, 6.336, accuracy: 0.001)
        XCTAssertEqual(tip.y, 18.994, accuracy: 0.001)
        for filled in [false, true] {
            let view = NSHostingView(rootView: RecordPinGlyph(filled: filled).fixedSize())
            XCTAssertEqual(view.fittingSize, CGSize(width: 13, height: 13))
        }
    }

    func testPinGlyphAndAmberFollowSelectionWithoutChangingControlSize() {
        let pin = ClipActionButton.pin(false) {}
        let unpin = ClipActionButton.pin(true) {}
        XCTAssertEqual(pin.symbol, "pin")
        XCTAssertEqual(unpin.symbol, "pin.fill")
        XCTAssertFalse(pin.emphasized)
        XCTAssertTrue(unpin.emphasized)
        XCTAssertEqual(pin.title, "Pin")
        XCTAssertEqual(unpin.title, "Unpin")
        XCTAssertEqual(ClipActionButton.amber(.dark), Color(.sRGB, red: 1, green: 177/255, blue: 58/255))
        XCTAssertEqual(ClipActionButton.amber(.light), Color(.sRGB, red: 173/255, green: 88/255, blue: 0))
        let size = CGSize(width: 22, height: 23)
        XCTAssertEqual(NSHostingView(rootView: pin.fixedSize()).fittingSize, size)
        XCTAssertEqual(NSHostingView(rootView: unpin.fixedSize()).fittingSize, size)
    }

    func testRecordingRevealNeverEnablesPasteOrLocationOnEitherSurface() {
        let row = pinnedRow()
        for menu in [true, false] {
            var view = HistoryRowView(row: row, isSelected: true, isMasked: false, inlineActions: true,
                                      rowButtons: menu ? .menu : .history, isMenu: menu)
            XCTAssertTrue(view.pasteEnabled)
            for revealed in [false, true] {
                view = HistoryRowView(row: row, isSelected: true, isMasked: !revealed, inlineActions: true,
                                      rowButtons: menu ? .menu : .history, isMenu: menu)
                view.recordingMaskEnabled = true
                view.revealed = revealed
                XCTAssertFalse(view.pasteEnabled)
                XCTAssertTrue(view.visibleActions.contains(.paste))
                XCTAssertTrue(view.visibleActions.contains(.pin(pinned: true)))
                XCTAssertEqual(view.visibleActions.contains(.more), menu)
            }
        }
        let proxy = HistoryRow(id: UUID(), primaryType: .file, sourceBundleID: nil, sourceAppName: nil,
                               capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
                               byteSize: 0, preview: "", labels: [], isProxy: true, fileAvailability: .available)
        var view = HistoryRowView(row: proxy, isSelected: true, isMasked: false, inlineActions: true)
        XCTAssertTrue(view.visibleActions.contains(.location))
        view.recordingMaskEnabled = true
        view.revealed = true
        XCTAssertFalse(view.visibleActions.contains(.location))
        XCTAssertFalse(view.pasteEnabled)
        let commands = RecordingRowMenu.sections(for: proxy, locked: false).flatMap { $0 }.compactMap(\.action)
        XCTAssertTrue(commands.contains(.togglePin))
        XCTAssertFalse(commands.contains(.showInFinder))
        XCTAssertFalse(commands.contains(.paste))
        XCTAssertFalse(commands.contains(.copyWithoutPasting))
        XCTAssertTrue(RecordingRowMenu.sections(for: row, locked: true).isEmpty)
    }

    func testWrappingPreservesOrderAndFitsExactBoundariesWithoutAnEmptyFirstLine() {
        let sizes = [CGSize(width: 50, height: 25), CGSize(width: 60, height: 27),
                     CGSize(width: 120, height: 25), CGSize(width: 40, height: 25)]
        let frames = FilterFlowLayout.frames(sizes: sizes, width: 114)
        XCTAssertEqual(frames.map(\.size), sizes)
        XCTAssertEqual(frames.map(\.minX), [0, 54, 0, 0])
        XCTAssertEqual(frames.map(\.minY), [0, 0, 31, 60])
        XCTAssertEqual(FilterFlowLayout.frames(sizes: sizes, width: 113)[1].minY, 29)
        XCTAssertEqual(FilterFlowLayout.frames(sizes: sizes, width: 30)[0].minY, 0)
        XCTAssertTrue(FilterFlowLayout.frames(sizes: [], width: 0).isEmpty)
    }

    private struct FilterFixture: View {
        let model: HistoryPanelViewModel
        @FocusState private var focus: HistoryFilterFocus?

        var body: some View {
            HistoryFilters(viewModel: model, focus: $focus)
        }
    }

    func testFilterBarOnlyGrowsWhenWrappingIsOnAndPillsDoNotFit() throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let model = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto))
        model.activeFilter = .personalInfo
        func height(_ width: CGFloat) -> CGFloat {
            let host = NSHostingController(rootView: FilterFixture(model: model))
            return host.sizeThatFits(in: CGSize(width: width, height: 300)).height
        }
        let oneLine = height(420)
        XCTAssertEqual(height(115), oneLine)
        model.settings.wrapFilters = true
        XCTAssertGreaterThan(height(115), oneLine)
        XCTAssertEqual(height(420), oneLine, accuracy: 1)
        model.settings.wrapFilters = false
        XCTAssertEqual(height(115), oneLine)
        XCTAssertEqual(model.activeFilter, .personalInfo)
    }

    /// Editing holds the whole bar, and every part of it fades to the same 35% as in the design.
    func testHeldFilterBarFadesEveryControlAlike() throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let model = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto))
        let size = CGSize(width: 420, height: 43)

        /// The strongest difference from the white background between two positions of the bar.
        func ink(held: Bool, _ range: Range<Int>) throws -> Double {
            let view = LaidOutView(FilterFixture(model: model).disabled(held).background(.white), size: size)
            defer { view.close() }
            let bitmap = try view.bitmap()
            var strongest = 0
            for x in range {
                for y in 8..<35 {
                    strongest = max(strongest, try bitmap.rgb(CGFloat(x), CGFloat(y), width: size.width)
                        .reduce(765, -))
                }
            }
            return Double(strongest)
        }

        for (name, range) in [("set", 14..<80), ("filter", 104..<140), ("all filters", 384..<406)] {
            let normal = try ink(held: false, range)
            XCTAssertGreaterThan(normal, 200, name)
            XCTAssertEqual(try ink(held: true, range) / normal, 0.35, accuracy: 0.06, name)
        }
    }

    func testWrappedFiltersTakeTheirOwnHeightUntilTheyHaveToScroll() {
        func height(_ content: CGFloat) -> CGFloat {
            let view = WrappedFilterHeight { ScrollView { Color.clear.frame(height: content) } }
            return NSHostingView(rootView: view.frame(width: 120)).fittingSize.height
        }
        XCTAssertEqual(height(90), 90)
        XCTAssertEqual(height(146), 146)
        XCTAssertEqual(height(300), 140)
    }

    func testLayoutSelectionCommitsOnceAndPreservesWrappingDensityAndStripLimit() {
        var settings = AppSettings.default
        settings.quickStripRows = 3
        settings.rowDensity = .rich
        var writes = 0
        let binding = Binding(get: { settings }, set: { settings = $0; writes += 1 })
        let controls = ViewSettingsControls(settings: binding)
        XCTAssertEqual(controls.wrapSwitch.title, "Wrap filters")
        XCTAssertFalse(controls.wrapSwitch.isOn)
        controls.wrapSwitch.isOn = true
        var selections: [HistoryLayoutChoice] = []
        let choices = HistoryLayoutChoices(settings: binding) { selections.append($0) }
        for choice in [HistoryLayoutChoice.peek, .strip, .list, .side] {
            let previous = writes
            choices.choose(choice)
            XCTAssertEqual(writes, previous + 1)
            XCTAssertEqual(selections.last, choice)
            XCTAssertEqual(HistoryLayoutChoice(settings), choice)
            XCTAssertEqual(settings.rowDensity, .rich)
            XCTAssertEqual(settings.quickStripRows, 3)
            XCTAssertTrue(settings.wrapFilters)
            if choice == .strip {
                XCTAssertEqual(HistoryLayoutChoice(settings, showingFullHistory: true), .peek)
            }
        }
        XCTAssertEqual(selections, [.peek, .strip, .list, .side])
        controls.wrapSwitch.isOn = false
        XCTAssertFalse(settings.wrapFilters)
        XCTAssertTrue(settings.previewPaneEnabled)
    }

    func testAllFourLayoutCardsReserveDoubleTheDesignHeight() {
        let choices = HistoryLayoutChoices(settings: .constant(.default))
        XCTAssertEqual(HistoryLayoutChoice.allCases.map(\.title), ["Side preview", "Space peek", "List only", "Quick strip"])
        for option in HistoryLayoutChoice.allCases {
            let card = choices.card(option).frame(width: 156).fixedSize(horizontal: false, vertical: true)
            XCTAssertEqual(NSHostingView(rootView: card).fittingSize.height, 68, accuracy: 1)
        }
    }

    func testStripResizeAnchorsOppositeEdgeAndReflowsOnlyAtCardBoundaries() {
        let layout = StripLayout(limit: 2, itemCount: 17)
        let visible = CGRect(x: 0, y: 0, width: 1600, height: 1000)
        let start = CGRect(x: 300, y: 500, width: 984, height: 295)
        XCTAssertEqual(StripLayout.card, CGSize(width: 100, height: 114))
        XCTAssertEqual(StripLayout.columns(width: start.width), 9)
        XCTAssertEqual(StripLayout.columns(width: start.width - 1), 8)
        for left in [false, true] {
            let drag = StripResize(left: left, initial: start, startX: left ? start.minX : start.maxX)
            let direction: CGFloat = left ? 1 : -1
            let narrow = drag.frame(at: drag.startX + direction, visible: visible, layout: layout)
            XCTAssertEqual(narrow.width, 983)
            XCTAssertEqual(narrow.height, 322)
            XCTAssertEqual(narrow.maxY, start.maxY)
            XCTAssertEqual(left ? narrow.maxX : narrow.minX, left ? start.maxX : start.minX)
            let smallest = drag.frame(at: drag.startX + direction * 2000, visible: visible, layout: layout)
            XCTAssertEqual(smallest.width, 348)
            let widest = drag.frame(at: drag.startX - direction * 2000, visible: visible, layout: layout)
            XCTAssertEqual(left ? widest.minX : widest.maxX, left ? visible.minX : visible.maxX)
            XCTAssertGreaterThan(widest.width, 984)
        }
    }

    func testWrappedStripUsesColumnsForVerticalArrowsAndNeighborsForHorizontalArrows() {
        func key(_ code: UInt16, columns: Int) -> PanelKeyCommand? {
            PanelKeyCommand.resolve(key: code, characters: nil, flags: [], mode: .strip,
                                    editing: false, locked: false, stripColumns: columns)
        }
        XCTAssertEqual(StripLayout(limit: 4, itemCount: 7).verticalStep(width: 800), 1)
        XCTAssertEqual(StripLayout(limit: 1, itemCount: 8).verticalStep(width: 800), 1)
        XCTAssertEqual(StripLayout(limit: 4, itemCount: 8).verticalStep(width: 800), 7)
        XCTAssertEqual(key(125, columns: 1), .navigate(1))
        XCTAssertEqual(key(125, columns: 7), .navigate(7))
        XCTAssertEqual(key(126, columns: 7), .navigate(-7))
        XCTAssertEqual(key(124, columns: 7), .navigate(1))
        XCTAssertEqual(key(123, columns: 7), .navigate(-1))
    }

    func testStripPeekResizesHostAndWindowThenCollapsesWithoutChangingRows() throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        var settings = AppSettings.default
        settings.quickStripMode = true
        settings.quickStripRows = 4
        let model = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto), settings: settings)
        model.requestOpen()
        let row = pinnedRow()
        model.rows = [row]
        model.select(row.id)
        let panel = PanelWindow(rootView: QuickStripView(viewModel: model))
        defer { panel.close() }
        func checkHeight(_ height: CGFloat) {
            panel.configure(for: model)
            XCTAssertEqual(panel.frame.height, height, accuracy: 1)
            let host = NSHostingController(rootView: QuickStripView(viewModel: model))
            XCTAssertEqual(host.sizeThatFits(in: CGSize(width: 800, height: 700)).height, height)
        }
        checkHeight(174)
        model.togglePeek()
        XCTAssertEqual(model.peekedID, row.id)
        checkHeight(453) // One occupied row, a 9-point gap and a 270-point peek.
        model.closePeek()
        checkHeight(174)
        XCTAssertEqual(model.settings.quickStripRows, 4)
        XCTAssertEqual(model.stripRows.map(\.shortcutDigit), [7])
    }
}
#endif
