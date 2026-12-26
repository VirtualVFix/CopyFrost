// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyFrostCore
import SwiftUI
import XCTest
@testable import CopyFrostUI

extension SettingsHeadingTests {
    func testAboutRequiresAnActionAndInvokesItOnlyInGeneral() throws {
        var opens = 0
        let view = SettingsView(settings: .constant(.default), onAbout: { opens += 1 })
        let about = try XCTUnwrap(view.aboutAction(in: .general))
        XCTAssertEqual(opens, 0)
        about()
        XCTAssertEqual(opens, 1)
        XCTAssertNil(view.aboutAction(in: .view))
        XCTAssertNil(SettingsView(settings: .constant(.default)).aboutAction(in: .general))
        XCTAssertEqual(opens, 1)
    }

    func testLayoutDescriptionsFollowTheAssignedShortcutAndAvailability() {
        var settings = AppSettings.default
        settings.pasteOnSelect = false
        XCTAssertEqual(HistoryLayoutChoice.allCases.map { $0.settingsDescription(in: settings) }, [
            "Select a row to read it beside the list.",
            "Click or use ↑ ↓ to expand one item at a time.",
            "Press Space when you want a preview.",
            "Browse cards and press Space to peek."
        ])
        settings.shortcuts.bindings[.peek] = LocalShortcut(key: "p", modifiers: .option)
        settings.pasteOnSelect = true
        XCTAssertEqual(HistoryLayoutChoice.peek.settingsDescription(in: settings),
                       "Turn off Copy on click to enable Space peek.")
        #if COPYFROST_AUTO_PASTE
        settings.autoPasteEnabled = true
        XCTAssertEqual(HistoryLayoutChoice.peek.settingsDescription(in: settings),
                       "Turn off Paste on click to enable Space peek.")
        XCTAssertEqual(HistoryLayoutChoice.peek.settingsDescription(in: settings, allowed: false),
                       "Turn off Copy on click to enable Space peek.")
        #endif
        XCTAssertEqual(HistoryLayoutChoice.list.settingsDescription(in: settings),
                       "Press ⌥P when you want a preview.")
        XCTAssertEqual(HistoryLayoutChoice.strip.settingsDescription(in: settings),
                       "Browse cards and press ⌥P to peek.")
    }

    func testSettingsCardDrawsLeadingGlyphAndTrailingSelection() throws {
        for selected in [false, true] {
            let card = SettingsLayoutCard(choice: .side, selected: selected, settings: .default)
                .frame(width: 320)
                .fixedSize(horizontal: false, vertical: true)
                .environment(\.colorScheme, .light)
                .background(Color.white)
            let renderer = ImageRenderer(content: card)
            renderer.scale = 2
            let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
            let middle = bitmap.pixelsHigh / 2
            func bluePixels(_ columns: Range<Int>) throws -> Int {
                var count = 0
                for y in (middle - 16)..<(middle + 16) {
                    for x in columns {
                        let color = try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                        if color.blueComponent - color.redComponent > 0.4 { count += 1 }
                    }
                }
                return count
            }
            XCTAssertGreaterThan(try bluePixels(16..<52), 30)
            let radio = try bluePixels(592..<624)
            XCTAssertEqual(radio > 200, selected)
        }
    }
}
#endif
