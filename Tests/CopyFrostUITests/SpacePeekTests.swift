// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import CryptoKit
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class SpacePeekTests: XCTestCase {
    private func model(strip: Bool, text: String) async throws -> HistoryPanelViewModel {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        var settings = AppSettings.default
        settings.previewPaneEnabled = false
        settings.pasteOnSelect = false
        let vm = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto),
                                       settings: settings, availableTransforms: [.builtin(.trimWhitespace)])
        await vm.reload()
        vm.displayMode = strip ? .strip : .full
        let row = HistoryRow(id: UUID(), primaryType: .text, sourceBundleID: nil, sourceAppName: nil,
                             capturedAt: .distantPast, expiresAt: nil, pinned: false, redacted: false,
                             byteSize: text.utf8.count, preview: text, labels: [], hasPlainText: true, revision: UUID())
        vm.rows = [row]
        vm.selectedID = row.id
        vm.peekedID = row.id
        vm.detail = ItemDetail(id: row.id, body: .text(text), formats: [], sourceAppName: nil,
                               sourceBundleID: nil, capturedAt: row.capturedAt, expiresAt: nil, byteSize: row.byteSize)
        return vm
    }

    private func height(_ vm: HistoryPanelViewModel, width: CGFloat, room: CGFloat = 600) -> CGFloat {
        let controller = PreviewController()
        controller.bind(to: vm)
        let proposal = CGSize(width: width, height: room)
        if vm.displayMode == .strip {
            let strip = QuickStripView(viewModel: vm, drag: ClipReorder(), previewController: controller)
            return NSHostingController(rootView: strip).sizeThatFits(in: proposal).height
        }
        let pane = DetailPaneView(detail: vm.detail, row: vm.rows.first, isMaskedForRecording: false,
                                  fixedPaneWidth: false, viewModel: vm, controller: controller)
        return NSHostingController(rootView: pane).sizeThatFits(in: proposal).height
    }

    func testOneLineFitsBetweenTopInsetAndActionsInBothPeeks() async throws {
        for strip in [false, true] {
            let vm = try await model(strip: strip, text: "One line")
            // The strip adds its cards and the gap. Both Peeks draw a line above the actions.
            let base: CGFloat = (strip ? 174 + 9 : 0) + 8 + 1
            let reading = height(vm, width: 520) - base - 12 - 11 - 28 - 11
            XCTAssertGreaterThanOrEqual(reading, 14)
            XCTAssertLessThanOrEqual(reading, 24)
            XCTAssertEqual(height(vm, width: 380) - height(vm, width: 520), 35, accuracy: 1)
        }
    }

    func testLongTextStopsAtReadingLimitInHistoryAndGrowsWithTheScreenInTheStrip() async throws {
        let text = String(repeating: "Line\n", count: 40)
        let list = try await model(strip: false, text: text)
        XCTAssertEqual(height(list, width: 520), 12 + 172 + 9 + 11 + 28 + 11, accuracy: 1)

        let strip = try await model(strip: true, text: text)
        let whole = height(strip, width: 520, room: 3_000)
        let lines: CGFloat = 40 * 16
        XCTAssertGreaterThan(whole, 174 + 9 + lines, "All forty lines show when the screen has room")
        XCTAssertLessThan(whole, 1_500)
        XCTAssertEqual(height(strip, width: 520, room: 600), 600, accuracy: 1)
    }

    func testStripShowsAllColorFormatsWithoutScrolling() async throws {
        func color(strip: Bool) async throws -> HistoryPanelViewModel {
            let vm = try await model(strip: strip, text: "#336699")
            let old = try XCTUnwrap(vm.rows.first)
            vm.rows = [HistoryRow(id: old.id, primaryType: .color, sourceBundleID: nil, sourceAppName: nil,
                                  capturedAt: old.capturedAt, expiresAt: nil, pinned: false, redacted: false,
                                  byteSize: 7, preview: "#336699", labels: [], hasPlainText: true,
                                  revision: UUID())]
            return vm
        }
        let list = try await color(strip: false)
        XCTAssertEqual(height(list, width: 520), 12 + 172 + 9 + 11 + 28 + 11, accuracy: 1)
        // The sample is 76 points and each of the five formats takes at least 29.
        let strip = try await color(strip: true)
        let formats: CGFloat = 5 * 29
        let least: CGFloat = 174 + 9 + 12 + 76 + 12 + formats
        XCTAssertGreaterThan(height(strip, width: 520), least)
    }

    private func missingProxy(_ status: FileAvailability, id: UUID = UUID(), revision: UUID = UUID(),
                              expiresAt: Date? = nil) -> HistoryRow {
        HistoryRow(id: id, primaryType: .file, sourceBundleID: nil, sourceAppName: nil,
                   capturedAt: .distantPast, expiresAt: expiresAt, pinned: false, redacted: false,
                   byteSize: 0, preview: "", labels: [], revision: revision,
                   fileAvailability: status, referenceName: "Sample.pdf")
    }

    func testStripShowDetailsExpandsMissingProxiesWithoutAuthorizingContent() async throws {
        let vm = try await model(strip: true, text: "One line")
        defer { vm.panelDidHide() }
        let text = try XCTUnwrap(vm.rows.first)
        vm.closePeek()
        vm.performMenuAction(.showDetails, rowID: text.id)
        XCTAssertTrue(text.isSelectedInPreview(vm))
        XCTAssertNotNil(vm.detailTask)
        XCTAssertGreaterThan(height(vm, width: 520), StripLayout.singleRow.height)

        vm.beginDelivery = {
            XCTFail("Missing proxies must not start delivery")
            return nil
        }
        for status in [FileAvailability.inBin, .deleted, .unavailable] {
            let row = missingProxy(status)
            vm.rows = [text, row]
            vm.performMenuAction(.showDetails, rowID: row.id)
            XCTAssertEqual(vm.peekedID, row.id)
            XCTAssertTrue(row.isSelectedInPreview(vm), "\(status)")
            XCTAssertGreaterThan(height(vm, width: StripLayout.minimumWidth), StripLayout.singleRow.height)
            XCTAssertNil(PreviewIdentity.selected(in: vm))
            XCTAssertNil(vm.detailTask)
            XCTAssertNil(vm.detail)
            vm.performMenuAction(.paste, rowID: row.id)
            vm.performMenuAction(.copyWithoutPasting, rowID: row.id)
            let access = PreviewActionAccess(row: row, recording: false, revealed: false)
            XCTAssertFalse(access.canSave)
            XCTAssertNil(access.transformTarget(file: true, editable: true))
            vm.closePeek()
            XCTAssertFalse(row.isSelectedInPreview(vm))
            // Peek and Space open the status and Locate, and read nothing.
            XCTAssertEqual(StripLayout.selectedCard(in: vm)?.id, row.id)
            vm.togglePeek()
            XCTAssertEqual(vm.peekedID, row.id)
            XCTAssertNil(vm.detailTask)
            XCTAssertNil(vm.detail)
            XCTAssertNil(PreviewIdentity.selected(in: vm))
            vm.togglePeek()
            XCTAssertNil(vm.peekedID)
            XCTAssertEqual(height(vm, width: 520), StripLayout.singleRow.height)
        }
    }

    func testSpaceOpensAndClosesTheStatusOfAMissingOriginalInTheStrip() async throws {
        func space(_ vm: HistoryPanelViewModel, _ row: HistoryRow) -> PanelKeyCommand? {
            vm.rows = [row]
            vm.selectedID = row.id
            return .resolve(key: 49, characters: " ", flags: [], mode: vm.displayMode, editing: false,
                            locked: vm.isLocked, peekEnabled: vm.canTogglePeek)
        }
        let strip = try await model(strip: true, text: "One line")
        defer { strip.panelDidHide() }
        let text = try XCTUnwrap(strip.rows.first)
        strip.closePeek()
        XCTAssertEqual(space(strip, text), .peek)
        for status in [FileAvailability.inBin, .deleted, .unavailable] {
            let row = missingProxy(status)
            XCTAssertEqual(space(strip, row), .peek, "\(status)")
            strip.togglePeek()
            XCTAssertEqual(strip.peekedID, row.id)
            XCTAssertNil(strip.detailTask, "Nothing is read for it")
            XCTAssertEqual(space(strip, row), .peek, "A second Space closes it")
            strip.togglePeek()
            XCTAssertNil(strip.peekedID)
        }
        let damaged = HistoryRow(id: UUID(), primaryType: .text, sourceBundleID: nil, sourceAppName: nil,
                                 capturedAt: .distantPast, expiresAt: nil, pinned: false, redacted: false, byteSize: 0,
                                 preview: "", labels: [], unreadable: true, revision: UUID(), isDamaged: true)
        XCTAssertNil(space(strip, damaged))
        XCTAssertNil(space(strip, missingProxy(.deleted, expiresAt: .distantPast)))
        strip.isMaskedForRecording = true
        XCTAssertNil(space(strip, missingProxy(.deleted)))

        let list = try await model(strip: false, text: "One line")
        defer { list.panelDidHide() }
        XCTAssertNil(space(list, missingProxy(.deleted)), "A list row shows its status without Peek")
    }

    func testStripMissingProxyDetailsLoseAccessOnExpiryMaskOrLock() async throws {
        for lock in [false, true] {
            let vm = try await model(strip: true, text: "One line")
            defer { vm.panelDidHide() }
            let revision = UUID()
            let row = missingProxy(.deleted, revision: revision)
            vm.rows = [row]
            vm.showDetails(rowID: row.id)
            XCTAssertTrue(row.isSelectedInPreview(vm))

            vm.rows = [missingProxy(.deleted, id: row.id, revision: revision, expiresAt: .distantPast)]
            XCTAssertNil(StripLayout.selectedCard(in: vm))
            XCTAssertFalse(row.isSelectedInPreview(vm))
            vm.closePeek()
            vm.showDetails(rowID: row.id)
            XCTAssertNil(vm.peekedID)

            vm.rows = [row]
            vm.showDetails(rowID: row.id)
            XCTAssertTrue(row.isSelectedInPreview(vm))
            if lock { vm.setLocked(true) } else { vm.isMaskedForRecording = true }
            XCTAssertNil(vm.peekedID)
            XCTAssertNil(StripLayout.selectedCard(in: vm))
            XCTAssertFalse(row.isSelectedInPreview(vm))
            vm.togglePeek()
            XCTAssertNil(vm.peekedID)
        }
    }

    func testClosedStripKeepsOneRowAndNoPreviewGap() async throws {
        let vm = try await model(strip: true, text: "One line")
        XCTAssertEqual(StripLayout.selectedCard(in: vm)?.id, vm.peekedID)
        vm.closePeek()
        XCTAssertNil(vm.detail)
        XCTAssertEqual(height(vm, width: 520), 174, accuracy: 1)
    }
}
#endif
