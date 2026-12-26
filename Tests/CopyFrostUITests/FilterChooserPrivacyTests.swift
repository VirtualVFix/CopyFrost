// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import CryptoKit
import SwiftUI
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

/// The All filters popover is its own window, so hiding the panel content behind it is not enough.
@MainActor
final class FilterChooserPrivacyTests: XCTestCase {
    private func popovers() -> [NSWindow] {
        NSApp.windows.filter { $0.isVisible && NSStringFromClass(type(of: $0)).contains("Popover") }
    }

    private func waited(for condition: () -> Bool) async throws -> Bool {
        for _ in 0..<150 {
            if condition() { return true }
            try await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    private func model() async throws -> HistoryPanelViewModel {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        var settings = AppSettings.default
        settings.customHistoryFilters = [ActivityFilterRule(id: "synthetic", name: "Synthetic receipts",
                                                            conditions: [.init(.text, "receipt*")])]
        let model = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto), settings: settings)
        model.requestOpen()
        await model.reload()
        return model
    }

    private static let hiding: [(name: String, hide: @MainActor (HistoryPanelViewModel) -> Void)] = [
        ("mask", { $0.isMaskedForRecording = true }), ("lock", { $0.setLocked(true) }), ("hide", { $0.panelDidHide() })
    ]

    func testTheFilterChooserDoesNotComeBackAfterHistoryWasHidden() async throws {
        for (name, hide) in Self.hiding {
            let model = try await model()
            model.choosingFilter = true
            hide(model)
            XCTAssertFalse(model.choosingFilter, name)
        }
    }

    func testMaskingLockingOrHidingClosesTheOpenFilterChooserWindow() async throws {
        _ = NSApplication.shared
        for (name, hide) in Self.hiding {
            let model = try await model()
            let panel = PanelWindow(rootView: HistoryPanelView(viewModel: model))
            defer { panel.close() }
            panel.setContentSize(NSSize(width: 720, height: 560))
            panel.makeKeyAndOrderFront(nil)
            _ = try await waited { panel.isVisible }
            XCTAssertTrue(popovers().isEmpty, name)
            model.choosingFilter = true
            let opened = try await waited { !self.popovers().isEmpty }
            let windows = NSApp.windows.filter(\.isVisible).map { NSStringFromClass(type(of: $0)) }
            XCTAssertTrue(opened, "\(name): the chooser must open first, visible windows \(windows)")
            hide(model)
            let closed = try await waited { self.popovers().isEmpty }
            XCTAssertTrue(closed, "\(name): custom filter names must not stay on screen")
        }
    }
}
#endif
