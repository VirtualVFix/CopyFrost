// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import XCTest
import CryptoKit
import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class ViewPreviewActionTests: XCTestCase {
    private func image(id: UUID = UUID(), revision: UUID? = UUID()) -> HistoryRow {
        HistoryRow(id: id, primaryType: .image, sourceBundleID: nil, sourceAppName: nil,
                   capturedAt: .distantPast, expiresAt: nil, pinned: false, redacted: false,
                   byteSize: 1, preview: "", labels: [], hasPlainText: false, revision: revision)
    }

    private func model(_ row: HistoryRow) async throws -> HistoryPanelViewModel {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        var settings = AppSettings.default
        settings.previewPaneEnabled = true
        settings.pasteOnSelect = false
        let vm = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto),
                                       settings: settings, availableTransforms: [.builtin(.trimWhitespace)])
        await vm.reload()
        vm.rows = [row]
        vm.selectedID = row.id
        return vm
    }

    func testUnpinnedImageTransformOccupiesSameActionRowAsPinnedInPreviewAndPeek() async throws {
        let row = image()
        let vm = try await model(row)
        let controller = PreviewController()
        controller.bind(to: vm)
        XCTAssertEqual(ActivityMediaAction.available(for: row), [.dimensions])
        XCTAssertNil(PreviewActionAccess(row: row, recording: false, revealed: false)
            .transformTarget(file: false, editable: false))

        for peek in [false, true] {
            vm.settings.previewPaneEnabled = !peek
            vm.peekedID = peek ? row.id : nil
            XCTAssertTrue(ActivityMediaAction.dimensions.isSelected(row, in: vm))
            // At these widths the extra 120-point Transform forces exactly one wrap.
            func height() -> CGFloat {
                let pane = DetailPaneView(detail: nil, row: row, isMaskedForRecording: false,
                                          fixedPaneWidth: false, viewModel: vm, controller: controller)
                return NSHostingView(rootView: pane.frame(width: peek ? 300 : 220).fixedSize()).fittingSize.height
            }
            vm.settings.activitySelections.transforms = "design"
            vm.onActivityMedia = nil
            let withoutHandler = height()
            vm.onActivityMedia = { _, _ in XCTFail("Layout must not start a review") }
            let pinned = height()
            XCTAssertEqual(pinned - withoutHandler, 35, accuracy: 1)
            vm.settings.activitySelections.transforms = "basic"
            XCTAssertEqual(height(), pinned, accuracy: 1)
        }
    }

    func testEligibleImageAddsOneHeaderIconAndGap() async throws {
        let row = image()
        let vm = try await model(row)
        let controller = PreviewController()
        controller.bind(to: vm)
        vm.onRequestExport = { _ in XCTFail("Layout must not export") }
        func width(_ item: HistoryRow) -> CGFloat {
            vm.rows = [item]
            let pane = DetailPaneView(detail: nil, row: item, isMaskedForRecording: false,
                                      fixedPaneWidth: false, viewModel: vm, controller: controller)
            return NSHostingView(rootView: pane.fixedSize()).fittingSize.width
        }
        let unversioned = image(id: row.id, revision: nil)
        XCTAssertEqual(width(row) - width(unversioned), 26 + 6, accuracy: 1)
    }

    func testStripRequiresOpenPeekEvenWithSidePreviewPreference() async throws {
        let row = image()
        let vm = try await model(row)
        vm.displayMode = .strip
        XCTAssertFalse(row.isSelectedInPreview(vm))
        vm.peekedID = row.id
        XCTAssertTrue(row.isSelectedInPreview(vm))
        vm.rows = [image(id: row.id)]
        XCTAssertFalse(row.isSelectedInPreview(vm))
        vm.closePeek()
        XCTAssertFalse(vm.rows[0].isSelectedInPreview(vm))
    }

    func testSaveForDisplayedImageRejectsReplacedRevisionAndClosedDetails() async throws {
        let row = image()
        let vm = try await model(row)
        let controller = PreviewController()
        controller.bind(to: vm)
        let access = PreviewActionAccess(row: row, recording: false, revealed: false)
        var sent: [HistoryRow] = []
        vm.onRequestExport = { sent.append($0) }
        func request() {
            access.requestSave(in: vm, controller: controller) { target in
                vm.requestSaveToFile(target.id)
            }
        }
        controller.showingDetails = true
        request()
        XCTAssertEqual(sent, [row])
        XCTAssertFalse(controller.showingDetails)
        request()
        vm.rows = [image(id: row.id)]
        controller.showingDetails = true
        request()
        XCTAssertEqual(sent, [row])
    }
}
#endif
