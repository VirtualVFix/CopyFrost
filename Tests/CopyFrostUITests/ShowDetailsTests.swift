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

/// "Show details" in the row menu opens the popover of the info button, in every layout.
@MainActor
final class ShowDetailsTests: XCTestCase {
    private enum Layout: String, CaseIterable { case side, peek, strip }

    private func popovers() -> [NSWindow] {
        NSApp.windows.filter { $0.isVisible && NSStringFromClass(type(of: $0)).contains("Popover") }
    }

    private func history(_ layout: Layout) async throws
        -> (HistoryPanelViewModel, PreviewController, PanelWindow, UUID) {
        _ = NSApplication.shared
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        for (age, text) in ["north note", "south note"].enumerated() {
            let bytes = Data(text.utf8)
            try await store.insert(ClipItem(
                contentRefs: [.init(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
                primaryType: .text, capturedAt: Date().addingTimeInterval(-Double(age) * 60), byteSize: bytes.count,
                contentHash: crypto.mac(bytes), encryption: .init(keyID: crypto.keyID)
            ))
        }
        var settings = AppSettings.default
        settings.previewPaneEnabled = layout == .side
        settings.quickStripMode = layout == .strip
        let model = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto), settings: settings)
        model.requestOpen()
        if layout == .strip { model.displayMode = .strip }
        await model.reload()
        let controller = PreviewController()
        let panel = PanelWindow(rootView: HistoryPanelView(viewModel: model, previewController: controller))
        panel.setContentSize(NSSize(width: layout == .strip ? 900 : 760, height: 560))
        panel.makeKeyAndOrderFront(nil)
        let target = try XCTUnwrap(model.rows.last?.id)
        return (model, controller, panel, target)
    }

    func testShowDetailsOpensTheInfoPopoverForTheRow() async throws {
        for layout in Layout.allCases {
            let (model, controller, panel, target) = try await history(layout)
            defer {
                controller.showingDetails = false
                panel.close()
            }
            XCTAssertNotEqual(model.selectedID, target, layout.rawValue)
            let before = popovers().count

            model.performMenuAction(.showDetails, rowID: target)
            _ = await reachedTestGate { controller.showingDetails && popovers().count > before }
            // A later reset of the preview must not take the popover away again.
            try await Task.sleep(for: .milliseconds(300))

            XCTAssertTrue(controller.showingDetails, layout.rawValue)
            XCTAssertGreaterThan(popovers().count, before, layout.rawValue)
            XCTAssertEqual(model.selectedID, target, layout.rawValue)
            XCTAssertEqual(model.peekedID, layout == .side ? nil : target, layout.rawValue)
            XCTAssertNil(model.detailsRequest, layout.rawValue)
        }
    }

    func testAMaskedRecordOpensNoDetails() async throws {
        let (model, controller, panel, target) = try await history(.side)
        defer { panel.close() }
        model.isMaskedForRecording = true

        model.openDetails(rowID: target)
        _ = await reachedTestGate { model.detailsRequest == nil }
        try await Task.sleep(for: .milliseconds(300))

        XCTAssertFalse(controller.showingDetails)
        model.isMaskedForRecording = false
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertFalse(controller.showingDetails, "the dropped request does not come back")
    }
}
#endif
