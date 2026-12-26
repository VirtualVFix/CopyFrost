// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class SettingsControlTests: XCTestCase {
    private func size(_ view: some View) -> CGSize {
        NSHostingView(rootView: view.fixedSize()).fittingSize
    }

    func testCategoryExpirationReservesSameWidthForEveryDuration() {
        let reference = SettingsRow("Text") { Color.clear.frame(width: 125, height: 21) }
        let width = size(reference).width
        XCTAssertGreaterThan(width, 125)
        let values: [TTLOption] = [.days(7), .forever, .months(12), .minutes(10), .hours(24),
                                   .weeks(52), .minutes(525_600), .seconds(31_536_000)]
        for value in values {
            XCTAssertTrue(value.isValid)
            let row = CategoryTTLRow(label: "Text", binding: .constant(value), identifier: "test.expiration")
            XCTAssertEqual(size(row).width, width, value.selectionTitle)
        }
    }

    func testNumberedRecorderAndModifierRowKeepTheirFootprint() {
        let combinations: [ShortcutModifiers] = [[], .command, .all]
        for flags in combinations {
            let shortcut = LocalShortcut(key: "1–9", modifiers: flags)
            let controls = NumberedShortcutControls(draft: .constant(shortcut))
            XCTAssertEqual(size(controls), CGSize(width: 344, height: 77 + 17 + 32))
        }
    }

    func testDeliveryWordingDistinguishesCopyFromPaste() {
        for automatic in [true, false] {
            let wording = DeliveryWording(autoPasteEnabled: automatic)
            XCTAssertEqual(wording.shortcutTitle(.numbered), automatic ? "Paste items 1–9" : "Copy items 1–9")
            XCTAssertEqual(wording.shortcutTitle(.numberedPlain),
                           automatic ? "Paste items 1–9 as text" : "Copy items 1–9 as text")
            XCTAssertEqual(wording.shortcutTitle(.paste), automatic ? "Paste selected item" : "Copy selected item")
            XCTAssertEqual(wording.shortcutTitle(.plain), automatic ? "Paste as text" : "Copy as text")
            XCTAssertEqual(wording.shortcutTitle(.repeatTransform), "Repeat last transform")
            XCTAssertEqual(wording.protectedConversionReason,
                           automatic ? "paste a protected conversion" : "copy a protected conversion")
        }
    }

    func testNumberedPasteRejectsConflictsAndRecoversAllNineSlots() {
        var preferences = ShortcutPreferences()
        preferences.bindings[.numbered] = LocalCommand.numberedPlain.standard
        XCTAssertNotNil(preferences.issue(for: .numbered))
        preferences.bindings[.numbered] = LocalShortcut(key: "1–9", modifiers: [])
        XCTAssertNotNil(preferences.issue(for: .numbered))
        preferences.bindings[.numbered] = LocalCommand.numbered.standard
        XCTAssertTrue(preferences.isValid)
        for slot in 1...9 {
            XCTAssertTrue(preferences.matches(.numbered, key: String(slot), modifiers: .command))
            XCTAssertTrue(preferences.matches(.numberedPlain, key: String(slot), modifiers: [.option, .command]))
        }
    }

    func testAppearanceChoicesUseTheSmallSegments() {
        let picker = ViewSettingsControls(settings: .constant(.default)).appearancePicker
        XCTAssertLessThanOrEqual(size(picker.fixedSize()).width, 181, "The design width must not cut a label")
        XCTAssertEqual(size(picker.frame(width: 181)), CGSize(width: 181, height: 28))
    }
}
#endif
