// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import AppKit
import CryptoKit
import SwiftUI
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class HistoryDividerTests: XCTestCase {
    private func withDivider(_ check: (PanelWindow, NSView, UserDefaults) throws -> Void) throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(340.0, forKey: PanelWindow.splitKey)
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let query = HistoryQuery(dbQueue: store.dbQueue, crypto: crypto)
        var settings = AppSettings.default
        settings.previewPaneEnabled = true
        let model = HistoryPanelViewModel(query: query, settings: settings)
        let panel = PanelWindow(rootView: HistoryPanelView(viewModel: model).defaultAppStorage(defaults))
        defer { panel.close() }
        panel.setContentSize(NSSize(width: 720, height: 560))
        let content = try XCTUnwrap(panel.contentView)
        content.layoutSubtreeIfNeeded()
        XCTAssertTrue(panel.isMovableByWindowBackground)
        XCTAssertTrue(panel.styleMask.contains(.resizable))
        let point = content.convert(NSPoint(x: 340.5, y: content.bounds.midY), to: content.superview)
        let hit = try XCTUnwrap(content.hitTest(point))
        XCTAssertFalse(hit.mouseDownCanMoveWindow)
        XCTAssertTrue(hit.acceptsFirstMouse(for: nil))
        guard hit.bounds.width == 9 else {
            return XCTFail("The divider must receive the mouse down across its nine-point hit area")
        }
        try check(panel, hit, defaults)
    }

    private func mouse(_ type: NSEvent.EventType, x: CGFloat, in panel: PanelWindow) throws -> NSEvent {
        try XCTUnwrap(NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: 280),
                                         modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
                                         context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
    }

    func testDividerOwnsOnlyTheNarrowStripAlongTheSplit() throws {
        try withDivider { panel, divider, _ in
            let content = try XCTUnwrap(panel.contentView)
            let rect = divider.convert(divider.bounds, to: content.superview)
            XCTAssertGreaterThan(rect.height, content.bounds.height / 2)
            for y in [rect.minY + 1, rect.midY, rect.maxY - 1] {
                for x in [rect.minX + 1, rect.midX, rect.maxX - 1] {
                    XCTAssertTrue(content.hitTest(NSPoint(x: x, y: y)) === divider)
                }
                for x in [rect.minX - 1, rect.maxX + 1] {
                    XCTAssertFalse(content.hitTest(NSPoint(x: x, y: y)) === divider)
                }
            }
        }
    }

    func testDragUsesWindowDisplacementAndPersistsOnlyOnRelease() throws {
        try withDivider { panel, divider, defaults in
            let frame = panel.frame
            divider.mouseDown(with: try mouse(.leftMouseDown, x: 343, in: panel))
            divider.mouseDragged(with: try mouse(.leftMouseDragged, x: 373, in: panel))
            panel.contentView?.layoutSubtreeIfNeeded()
            XCTAssertEqual(defaults.double(forKey: PanelWindow.splitKey), 340)
            divider.mouseUp(with: try mouse(.leftMouseUp, x: 383, in: panel))
            XCTAssertEqual(defaults.double(forKey: PanelWindow.splitKey), 380)
            XCTAssertEqual(panel.frame, frame)
        }
    }

    func testCancellationRejectsLateEventsAndNextDragClamps() throws {
        try withDivider { panel, divider, defaults in
            divider.mouseDown(with: try mouse(.leftMouseDown, x: 340, in: panel))
            divider.mouseDragged(with: try mouse(.leftMouseDragged, x: 410, in: panel))
            divider.cancelOperation(nil)
            divider.mouseDragged(with: try mouse(.leftMouseDragged, x: 430, in: panel))
            divider.mouseUp(with: try mouse(.leftMouseUp, x: 430, in: panel))
            XCTAssertEqual(defaults.double(forKey: PanelWindow.splitKey), 340)
            divider.mouseDown(with: try mouse(.leftMouseDown, x: 340, in: panel))
            divider.mouseUp(with: try mouse(.leftMouseUp, x: 50, in: panel))
            XCTAssertEqual(defaults.double(forKey: PanelWindow.splitKey), 266)
        }
    }
}
#endif
