// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class RowDeliveryWordingTests: XCTestCase {
    func row() -> HistoryRow {
        HistoryRow(id: UUID(), primaryType: .text, sourceBundleID: nil, sourceAppName: nil,
                   capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
                   byteSize: 4, preview: "Test", labels: [], hasPlainText: true,
                   quickNumber: 1, revision: UUID())
    }

    func checkButton(_ view: HistoryRowView, id: String, title: String, enabled: Bool = true) {
        XCTAssertTrue(view.visibleActions.contains(.paste), id)
        XCTAssertEqual(view.deliveryIdentifier, id)
        XCTAssertEqual(view.delivery.title, title, id)
        XCTAssertEqual(view.pasteEnabled, enabled, id)
    }

    private func checkHistory(automatic: Bool, title: String) async throws {
        let fixture = try CN91DeliveryFixture()
        let model = fixture.model
        defer { model.panelDidHide() }
        let id = try await fixture.insert(.text)
        model.settings.autoPasteEnabled = automatic
        model.settings.pasteOnSelect = false
        model.settings.inlineActions = true
        await model.reload()
        let item = try XCTUnwrap(model.rows.first)
        model.select(id)
        let panel = HistoryPanelView(viewModel: model)
        let view = panel.historyRow(item)
        checkButton(view, id: "history.row.paste", title: title)
        XCTAssertEqual(view.deliveryHint, title)
        view.onPasteRow()
        XCTAssertEqual(fixture.pastes.count, 1)
        let request = try XCTUnwrap(fixture.pastes.first)
        XCTAssertEqual(request.id, id)
        XCTAssertFalse(request.plain)
        XCTAssertNil(request.transform)
        XCTAssertTrue(fixture.copies.isEmpty)
        model.settings.pasteOnSelect = true
        XCTAssertFalse(panel.historyRow(item).visibleActions.contains(.paste))
    }

    func testManualHistoryButtonSaysCopy() async throws {
        try await checkHistory(automatic: false, title: "Copy")
    }

    #if COPYFROST_AUTO_PASTE
    func testAutomaticHistoryButtonAndExplicitCopyRemainDistinct() async throws {
        try await checkHistory(automatic: true, title: "Paste")
        let entries = RowMenuModel.sections(for: row(), isLocked: false).flatMap { $0 }
        XCTAssertEqual(entries.prefix(3).map(\.title), ["Paste", "Paste as text", "Copy without pasting"])
        XCTAssertEqual(entries.prefix(3).compactMap(\.action), [.paste, .pastePlainText, .copyWithoutPasting])
        XCTAssertEqual(entries.prefix(3).map(\.keyHint), [.returnKey, .optionReturn, nil])
    }
    #endif
}
#endif
