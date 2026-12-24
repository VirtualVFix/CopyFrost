// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyNestCore
import os
import SwiftUI
import XCTest
@testable import CopyNestUI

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
        XCTAssertEqual(height(rows, part: "rows"), compact, accuracy: 1)
        XCTAssertEqual(height(rows, part: "media"), 23 + 3 * 55 + 2, accuracy: 5)
    }

    func testFontControlsMatchThreeRegularRowsAndKeepEmbeddedSize() {
        let controls = ContentFontControls(settings: .constant(.default))
        let embedded = NSHostingView(rootView: controls.environment(\.settingsPart, "font")
            .frame(width: 690).fixedSize(horizontal: false, vertical: true)).fittingSize.height
        XCTAssertEqual(height(controls, part: "rows"), embedded, accuracy: 1)
        XCTAssertLessThan(embedded, 160)
        XCTAssertEqual(height(controls, part: "font"), 166, accuracy: 4)
    }
}
#endif
