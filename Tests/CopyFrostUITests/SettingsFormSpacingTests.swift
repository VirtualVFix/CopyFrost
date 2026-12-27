// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyFrostCore
import os
import SwiftUI
import XCTest
@testable import CopyFrostUI

@MainActor
final class SettingsFormSpacingTests: XCTestCase {
    private struct Height: PreferenceKey {
        static let defaultValue: CGFloat = 0
        static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
            value = max(value, nextValue())
        }
    }

    private func height(_ content: some View, part: String, width: CGFloat = 730) -> CGFloat {
        let measured = OSAllocatedUnfairLock(initialState: CGFloat.zero)
        let page = SettingsPage {
            content.background {
                GeometryReader { proxy in
                    Color.clear.preference(key: Height.self, value: proxy.size.height)
                }
            }
        }
        .environment(\.settingsPart, part)
        .onPreferenceChange(Height.self) { height in measured.withLock { $0 = height } }
        let host = NSHostingView(rootView: page)
        host.frame = NSRect(x: 0, y: 0, width: width, height: 535)
        host.layoutSubtreeIfNeeded()
        return measured.withLock { $0 }
    }

    /// What one more row adds to a group, without its separator.
    private func row(_ content: some View, part: String) -> CGFloat {
        height(SettingsGroup("Group") { content; content }, part: part)
            - height(SettingsGroup("Group") { content }, part: part) - 1
    }

    func testRowsTakeTheDesignHeights() {
        let captioned = SettingsSwitch("Title", note: "One line of guidance.", isOn: .constant(true))
        XCTAssertEqual(row(captioned, part: "setup"), 46.5, accuracy: 1)
        XCTAssertEqual(row(SettingsSwitch("Title", isOn: .constant(true)), part: "setup"), 36, accuracy: 1)
        XCTAssertEqual(row(captioned, part: "delivery"), 55.5, accuracy: 1)
        let expiration = CategoryTTLRow(label: "Text", binding: .constant(.days(30)), identifier: "test.expiration")
        XCTAssertEqual(row(expiration, part: "expiration"), 34, accuracy: 0.5)
        let popup = SettingsRow("History") {
            MenuField("History", selection: .constant(true), choices: [(true, "Paste on click"), (false, "Select")])
        }
        XCTAssertEqual(row(popup, part: "rows"), 38, accuracy: 1)
        XCTAssertEqual(row(popup, part: "content"), 40, accuracy: 1)
        let size = SizeLimitField("Size limit", bytes: .constant(AppSettings.bytesPerMegabyte),
                                  maximumBytes: AppSettings.maximumImageBytes, identifier: "test.size")
        XCTAssertEqual(row(size, part: "limits"), 55.5, accuracy: 1.5)
    }

    func testFileShortcutsHaveMoreRoomThanTheKeysAboveThem() {
        let captioned = SettingsRow("Save to File…", note: "One line of guidance.") { ShortcutKeycap("⇧⌘S") }
        let plain = SettingsRow("Save editor changes") { ShortcutKeycap("⌘S") }
        XCTAssertEqual(row(captioned, part: "keys"), 40, accuracy: 1)
        func file(_ content: some View) -> CGFloat {
            let one = SettingsGroup("File") { content }.environment(\.settingsFormSpacing, .form)
            let two = SettingsGroup("File") { content; content }.environment(\.settingsFormSpacing, .form)
            return height(two, part: "keys") - height(one, part: "keys") - 1
        }
        XCTAssertEqual(file(captioned), 52, accuracy: 1)
        XCTAssertEqual(file(plain), 42, accuracy: 1)
    }

    func testTransformPaneRowsTakeTheDesignHeights() {
        let captioned = SettingsSwitch("Title", note: "One line of guidance.", isOn: .constant(true))
        XCTAssertEqual(row(captioned, part: "format"), 47.5, accuracy: 1)
        let popup = SettingsRow("Line width") {
            MenuField("Line width", selection: .constant(true), choices: [(true, "Keep paragraphs")], height: 25)
        }
        XCTAssertEqual(row(popup, part: "format"), 37, accuracy: 1)
        let add = SettingsRow("Source apps") {
            Button("+ Add rule…") {}.buttonStyle(ReviewButtonStyle(compact: true))
        }
        XCTAssertEqual(row(add, part: "rules"), 35, accuracy: 1)
        XCTAssertEqual(row(add, part: "recipes"), 35, accuracy: 1)
    }

    /// Heading, a 25 point table heading, nine 25 point rows, the Restore footer and a one-line note.
    func testRowButtonTableEndsWithRestoreDefaultsInsideTheBox() {
        let table = ViewRowButtonControls(settings: .constant(.default))
        XCTAssertEqual(height(table, part: "rows", width: 1100), 16 + 7 + 279.5 + 7 + 15, accuracy: 4)
    }

    func testRadioChoicesTakeTheDesignHeight() {
        let radio = SettingsRadioGroup(title: "Delivery", selection: .constant(true), choices: [
            SettingsChoice(value: true, identifier: "first", title: "First", note: "First option", isDefault: true),
            SettingsChoice(value: false, identifier: "second", title: "Second", note: "Second option")
        ])
        let empty = height(SettingsGroup("Group") { Color.clear.frame(height: 100) }, part: "delivery")
        let filled = height(SettingsGroup("Group") { radio }, part: "delivery")
        // The group cancels its own row padding, 10 points, on both sides of the radio buttons.
        XCTAssertEqual(filled - empty + 120, 2 * 54 + 1, accuracy: 2)
    }

    func testMaskExampleTakesTheDesignWidth() {
        let sample = NSHostingView(rootView: SecretMaskSampleText(style: .showTail).fixedSize())
        XCTAssertEqual(sample.fittingSize.width, 131.5, accuracy: 4)
    }

    func testAClearedGlobalShortcutReadsNone() {
        XCTAssertEqual(GlobalShortcutControl.keys(nil), "None")
    }

    func testPanelShortcutsAndRestoreFitWithoutScrolling() {
        for peek in [false, true] {
            let shortcuts = LocalShortcutSettings(preferences: .constant(ShortcutPreferences()), peekEnabled: peek)
            let numbered = height(shortcuts, part: "keys")
            XCTAssertGreaterThan(numbered, 180)
            XCTAssertLessThan(numbered, 350)
            let panel = height(shortcuts, part: "panel")
            XCTAssertGreaterThan(panel, 420)
            // Leave room for both page insets around the heading, all twelve rows and Restore.
            XCTAssertLessThanOrEqual(panel, 535 - 15 - 18)
        }
    }

    func testCaptionedMediaRowsExpandOnlyInRegularForms() {
        let rows = SettingsGroup("Images", compact: true) {
            ForEach(0..<3) { _ in
                SettingsSwitch("Capture", note: "One line of guidance.", isOn: .constant(true))
            }
        }
        let compact = height(rows, part: "media", width: 508)
        XCTAssertTrue((140...165).contains(compact))
        XCTAssertEqual(height(rows, part: "builtins"), compact, accuracy: 1)
        XCTAssertEqual(height(rows, part: "media"), 23 + 3 * 55.5 + 2, accuracy: 3)
    }

    func testFontControlsMatchThreeRegularRowsAndKeepEmbeddedSize() {
        let controls = ContentFontControls(settings: .constant(.default))
        let embedded = NSHostingView(rootView: controls.environment(\.settingsPart, "font")
            .frame(width: 690).fixedSize(horizontal: false, vertical: true)).fittingSize.height
        XCTAssertEqual(height(controls, part: "builtins"), embedded, accuracy: 1)
        // Compact rows hold the same 28 point popups and buttons.
        XCTAssertEqual(embedded, 162, accuracy: 2)
        XCTAssertEqual(height(controls, part: "font"), 166, accuracy: 4)
    }
}
#endif
