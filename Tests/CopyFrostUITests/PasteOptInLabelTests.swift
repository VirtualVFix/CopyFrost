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
final class PasteOptInLabelTests: XCTestCase {
    func testEveryCopyHasTheCopyIconAndEveryPasteTheReturnArrow() {
        for (pastes, verb, symbol) in [(false, "Copy", "doc.on.doc"), (true, "Paste", "return")] {
            XCTAssertEqual(RowDeliveryLabels(autoPasteEnabled: pastes).symbol, symbol, verb)
            XCTAssertEqual(RowButton.paste.title(pastes: pastes), verb)
            XCTAssertEqual(RowButton.paste.symbol(pastes: pastes), symbol, verb)
            XCTAssertEqual(StripOption.pasteOnClick.title(pastes: pastes), verb + " on click")
            XCTAssertEqual(StripOption.pasteOnClick.symbol(pastes: pastes), symbol, verb)
            let option = SetupPreferences.clickOption(pastes: pastes)
            XCTAssertEqual(option.title, verb + " on click")
            XCTAssertEqual(option.symbol, symbol, verb)
        }
    }

    #if !COPYFROST_AUTO_PASTE
    /// A saved "on" from another build changes nothing here.
    func testABuildWithoutPasteNeverOffersOrNamesIt() {
        var settings = AppSettings.default
        settings.autoPasteEnabled = true
        settings.pasteOnSelect = true
        XCTAssertFalse(settings.pastes(allowed: true))
        XCTAssertEqual(settings.rowClickTitle(allowed: true), "Copy on click")
        for item in SettingsSearch.catalog {
            XCTAssertFalse(item.title.contains("active app"), item.id)
            XCTAssertNotEqual(item.id, "permissions.accessibility")
        }
    }
    #endif

    #if COPYFROST_AUTO_PASTE
    func testARefusedPermissionReadsCopyInThePanelTheRowMenuAndTheRow() async throws {
        let fixture = try CN91DeliveryFixture()
        let model = fixture.model
        defer { model.panelDidHide() }
        let id = try await fixture.insert(.text)
        model.settings.autoPasteEnabled = true
        model.settings.inlineActions = true
        model.settings.pasteOnSelect = false
        await model.reload()
        let row = try XCTUnwrap(model.rows.first)
        model.select(id)
        for (refused, verb, symbol) in [(true, "Copy", "doc.on.doc"), (false, "Paste", "return")] {
            model.showsAccessibilityHint = refused
            XCTAssertEqual(model.pastes, !refused)
            let entry = try XCTUnwrap(model.rowMenuSections(for: row).flatMap { $0 }.first { $0.id == "paste" })
            XCTAssertEqual(entry.title, verb)
            XCTAssertEqual(entry.systemImage, symbol, verb)
            let view = HistoryPanelView(viewModel: model).historyRow(row)
            XCTAssertEqual(view.delivery.title, verb)
            XCTAssertEqual(view.delivery.symbol, symbol, verb)
            XCTAssertEqual(StripOption.pasteOnClick.title(pastes: model.pastes), verb + " on click")
        }
    }

    func testViewSettingsSayCopyUntilMacOSAllowsTheKeyPress() {
        var settings = AppSettings.default
        settings.autoPasteEnabled = true
        settings.pasteOnSelect = true
        for (allowed, verb) in [(false, "Copy"), (true, "Paste")] {
            var controls = ViewSettingsControls(settings: .constant(settings))
            controls.canPaste = allowed
            XCTAssertEqual(settings.rowClickTitle(allowed: allowed), verb + " on click")
            XCTAssertEqual(settings.deferredRowClickTitle(menu: false, allowed: allowed), verb + " button")
            XCTAssertEqual(settings.deferredRowClickTitle(menu: true, allowed: allowed), verb + " button")
            XCTAssertEqual(StripClickChoice.paste.title(in: settings, allowed: allowed), verb + " on click")
            XCTAssertEqual(controls.clickHint, allowed ? "Click or press Return to paste into the last app. Arrows only select."
                           : "Click or press Return to copy for ⌘V. Arrows only select.")
        }
    }
    #endif
}
#endif
