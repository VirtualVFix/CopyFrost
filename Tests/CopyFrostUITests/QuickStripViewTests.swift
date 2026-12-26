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
final class QuickStripViewTests: XCTestCase {
    func testClickOptionChangesRowActivationWithoutChangingDelivery() {
        for automatic in [false, true] {
            var settings = AppSettings.default
            settings.autoPasteEnabled = automatic
            settings.pasteOnSelect = false
            settings.peekOnClick = true
            let controls = ViewSettingsControls(settings: Binding(get: { settings }, set: { settings = $0 }))
            controls.historyAction.wrappedValue.toggle()
            XCTAssertTrue(settings.pasteOnSelect)
            XCTAssertFalse(settings.peekOnClick)
            XCTAssertEqual(settings.autoPasteEnabled, automatic)
            controls.historyAction.wrappedValue.toggle()
            XCTAssertFalse(settings.pasteOnSelect)
            XCTAssertEqual(settings.autoPasteEnabled, automatic)
        }
    }

    func testStripArrowThenSpacePeeksAtNewSelectionWithoutPinning() throws {
        var pins: [UUID] = []
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let model = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto),
                                          onPin: { pins.append($0) })
        model.displayMode = .strip
        let rows = (0..<2).map { _ in
            HistoryRow(id: UUID(), primaryType: .text, sourceBundleID: nil, sourceAppName: nil,
                       capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
                       byteSize: 4, preview: "Test", labels: [])
        }
        model.rows = rows
        model.select(rows[0].id)
        let right = PanelKeyCommand.resolve(key: 124, characters: nil, flags: [], mode: .strip,
                                            editing: false, locked: false)
        guard case .navigate(let step) = right else { return XCTFail("Expected Right Arrow navigation") }
        model.moveSelection(by: step)
        XCTAssertEqual(model.selectedID, rows[1].id)
        XCTAssertEqual(PanelKeyCommand.resolve(key: 49, characters: " ", flags: [], mode: .strip,
                                               editing: false, locked: false), .peek)
        model.togglePeek()
        XCTAssertEqual(model.peekedID, rows[1].id)
        XCTAssertTrue(pins.isEmpty)
        model.togglePin(rowID: rows[0].id)
        XCTAssertEqual(pins, [rows[0].id])
    }

    func testExpandedStripPreservesWrapBoundaryOverflowAndScreenClamp() {
        var layout = StripLayout(limit: 2, itemCount: 17)
        let screen = CGSize(width: 1440, height: 900)
        XCTAssertEqual(layout.size(fitting: screen, preferredWidth: 984).height, 295)
        XCTAssertEqual(layout.size(fitting: screen, preferredWidth: 983).height, 322)
        layout.expanded = true
        XCTAssertEqual(layout.size(fitting: screen, preferredWidth: 984), CGSize(width: 984, height: 574))
        XCTAssertEqual(layout.size(fitting: screen, preferredWidth: 983), CGSize(width: 983, height: 601))
        XCTAssertEqual(layout.verticalStep(width: 983), 8)
        // The second card row gives way before the Peek has to scroll.
        XCTAssertEqual(layout.size(fitting: CGSize(width: 983, height: 550)), CGSize(width: 983, height: 174 + 9 + 270))
        XCTAssertEqual(layout.size(fitting: CGSize(width: 983, height: 450)), CGSize(width: 983, height: 450))
        XCTAssertEqual(layout.size(fitting: screen, preferredWidth: 348), CGSize(width: 348, height: 601))
    }

    func testStripReturnAndKeypadEnterUseSelectionAndRespectLock() {
        for key in [UInt16(36), 76] {
            XCTAssertEqual(PanelKeyCommand.resolve(key: key, characters: nil, flags: [], mode: .strip,
                                                   editing: false, locked: false), .paste(index: nil, plain: false))
            XCTAssertEqual(PanelKeyCommand.resolve(key: key, characters: nil, flags: [], mode: .strip,
                                                   editing: false, locked: true), .unlock)
        }
    }

    func testPanelUsesVisibleWidthAndRecoversOnLargerDisplay() {
        let small = CGRect(x: -1024, y: 30, width: 970, height: 720)
        let large = CGRect(x: 0, y: 24, width: 1440, height: 850)
        let strip = QuickStripView.stripSize
        XCTAssertEqual(PanelWindow.fittedSize(strip, visibleFrame: small).width, small.width)
        XCTAssertEqual(PanelWindow.fittedSize(strip, visibleFrame: large), strip)
        XCTAssertEqual(PanelWindow.fittedSize(QuickStripView.fullSize, visibleFrame: small), QuickStripView.fullSize)
    }

    func testStripFitsNarrowWidthProposals() throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let vm = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto))
        vm.displayMode = .strip
        let preview = String(repeating: "long preview ", count: 20)
        vm.rows = (0..<QuickStripView.cellCount).map { _ in
            HistoryRow(
                id: UUID(), primaryType: .text, sourceBundleID: nil, sourceAppName: nil,
                capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
                byteSize: preview.utf8.count, preview: preview, labels: []
            )
        }

        let host = NSHostingController(rootView: QuickStripView(viewModel: vm))
        let wide = host.sizeThatFits(in: QuickStripView.stripSize)
        XCTAssertGreaterThan(wide.width, 0)
        for width in [CGFloat(1024), 800] {
            let size = host.sizeThatFits(in: CGSize(width: width, height: wide.height))
            XCTAssertGreaterThan(size.width, 0)
            XCTAssertLessThanOrEqual(size.width, width)
            XCTAssertEqual(size.height, wide.height)
        }
    }
}
#endif
