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

    #if COPYFROST_LOGS
    func testLogFiltersKeepTheirSizeAcrossSelectionsAndFitMinimumWindow() {
        let available = SettingsLayout.windowMinWidth - SettingsLayout.sidebarWidth - 36
        for debug in [false, true] {
            for source in [LogSource?.none, .notice, .app] {
                for level in [LogLevel?.none, .warning, .error] {
                    let filters = LogFilters(source: .constant(source), level: .constant(level), showsDebug: debug)
                    let measured = size(filters)
                    XCTAssertEqual(measured.width, debug ? 323 : 275, accuracy: 4)
                    XCTAssertEqual(measured.height, 28)
                    XCTAssertLessThanOrEqual(measured.width, available)
                }
            }
        }
    }

    func testLogActionsAreAsWideAsTheirTitlesUpToTheLongNameLimit() {
        let actions: [(NoticeAction, NoticeActionRole, String)] = [
            (.grantClipboardAccess, .primary, "Grant access…"),
            (.reviewPermissions, .standard, "Review permissions…"),
            (.later, .cancel, "Later"),
            (.disableFolderWatching, .destructive, "Turn off folder watching"),
            (.stopWatchingFolder, .standard, "Stop watching Test"),
            (.stopWatchingFolder, .standard, "Stop watching " + String(repeating: "Test", count: 40))
        ]
        for (action, role, title) in actions {
            let descriptor = NoticeActionDescriptor(id: action, title: title, role: role)
            let past = noticeActionPastTenseLabel(for: action)
            for state in [NoticeActionState.enabled, .used(label: past, at: .distantPast)] {
                let button = LogActionButton(descriptor: descriptor, state: state, onAction: { _ in
                    XCTFail("Measuring a log action must not dispatch it")
                })
                let unlimited = Button {} label: {
                    if state == .enabled { Text(title) } else { Label(past, systemImage: "checkmark") }
                }.buttonStyle(ReviewButtonStyle(compact: true, rowHeight: 22))
                let measured = size(button)
                let natural = size(unlimited).width
                XCTAssertEqual(measured.height, 22)
                if natural <= 196 {
                    XCTAssertEqual(measured.width, natural, accuracy: 1, title)
                } else {
                    XCTAssertLessThanOrEqual(measured.width, 196)
                    XCTAssertGreaterThan(measured.width, 150)
                }
            }
        }
    }
    #endif

    func testAppearanceChoicesUseTheSmallSegments() {
        let picker = ViewSettingsControls(settings: .constant(.default)).appearancePicker
        XCTAssertLessThanOrEqual(size(picker.fixedSize()).width, 181, "The design width must not cut a label")
        XCTAssertEqual(size(picker.frame(width: 181)), CGSize(width: 181, height: 28))
    }
}
#endif
